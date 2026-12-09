#!/usr/bin/env python3
"""Check the seam corpora, versions one and two, against their CDDL.

Run through tools/check-cddl.sh, which supplies the pinned Python (with cbor2)
and the pinned CDDL validator. Invoked as `python3 -I tools/check_cddl.py`.
With no `--root` it checks contracts/seam/v1 and contracts/seam/v2, each against
its own CDDL and manifest, and exits non-zero when either fails.

For every example under contracts/seam/vN/examples the check proves:

* the manifest and the files agree (no unlisted file, no entry without a file);
* the readable rendering (`.diag`, CBOR diagnostic notation) and the binary
  (`.cbor`) are the same bytes: the rendering is parsed and encoded
  deterministically and compared with the binary;
* the CDDL rule named in the manifest accepts or rejects it as declared, and
  so does the union a decoder would use (`request`, `answer` or `refusal`);
* an invalid example differs from its named valid example exactly where the
  manifest says, and the validator's report names the declared fragment;
* every alternative of the unions `request`, `answer` and `refusal` has a valid
  example, whatever its position, and every `*-request`, `*-answer` and
  `*-refusal` rule is an alternative of its union; the schema defines each rule
  once, without `/=` or `//=` augmentation, which the census could not see;
* every evidence kind of the `evidence-kind` rule is listed by the profile of a valid
  session (version one) or a valid profile answer (version two) and is the `kind`
  of an evidence object in the witness of a valid answer whose operation admits it;
  the kinds and the admitting answers are read from the schema, never listed here;
* every output listed under `slices`, and every output entry that names a
  transaction of the corpus, is a byte-for-byte slice of that transaction's
  `body`; every transaction id listed under `transaction-ids` is the hash of
  the `body` it names.

Version two adds a census of what its schema says about points: the operations whose
request rules hold `at` are exactly the state reads the manifest declares; every
request holds `network`; every answer holds `network` and `at`; a witness appears only
on a state-read answer whose `at` names a point; and no valid example holds a session
identifier or an acquisition. It also derives, from every valid request and answer, the
records the format forbids (no `network`, no `at`, `at` set to "latest", a point on an
archive or provider request, a witness at the tip) and requires the example's rule and
its union to reject each, so that no rule is bound only by a listed invalid example.

`--write` regenerates every `.cbor` from its `.diag` (the rendering is the
source). `--root DIR` checks one directory, such as another copy of contracts/seam/v2.
"""
import argparse
import concurrent.futures
import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

import cbor2


# ---------------------------------------------------------------------------
# CBOR diagnostic notation: the subset the corpus uses.
#   integers, "text" (JSON escapes), h'hex' byte strings, [arrays], {maps},
#   null, true, false, and / comments /.
# ---------------------------------------------------------------------------

class DiagError(Exception):
    pass


TOKEN = re.compile(
    r"""\s+|/[^/]*/                      # whitespace and / comments /
      |(?P<hex>h'[0-9a-fA-F\s]*')
      |(?P<str>"(?:[^"\\\n]|\\.)*")
      |(?P<int>-?[0-9]+)
      |(?P<word>null|true|false)
      |(?P<punct>[\[\]{},:])
    """,
    re.X,
)


def tokens(text):
    pos = 0
    out = []
    while pos < len(text):
        m = TOKEN.match(text, pos)
        if not m:
            raise DiagError(f"unexpected input at offset {pos}: {text[pos:pos + 20]!r}")
        pos = m.end()
        kind = m.lastgroup
        if kind is not None:
            out.append((kind, m.group(kind)))
    return out


def parse_diag(text):
    toks = tokens(text)
    value, i = parse_item(toks, 0)
    if i != len(toks):
        raise DiagError("more than one item")
    return value


def parse_item(toks, i):
    if i >= len(toks):
        raise DiagError("unexpected end")
    kind, tok = toks[i]
    if kind == "int":
        return int(tok), i + 1
    if kind == "str":
        return json.loads(tok), i + 1
    if kind == "hex":
        digits = re.sub(r"\s", "", tok[2:-1])
        if len(digits) % 2:
            raise DiagError("odd number of hex digits")
        return bytes.fromhex(digits), i + 1
    if kind == "word":
        return {"null": None, "true": True, "false": False}[tok], i + 1
    if tok == "[":
        items = []
        i += 1
        if toks[i:i + 1] == [("punct", "]")]:
            return items, i + 1
        while True:
            item, i = parse_item(toks, i)
            items.append(item)
            sep = toks[i:i + 1]
            if sep == [("punct", ",")]:
                i += 1
            elif sep == [("punct", "]")]:
                return items, i + 1
            else:
                raise DiagError("expected , or ] in array")
    if tok == "{":
        out = {}
        i += 1
        if toks[i:i + 1] == [("punct", "}")]:
            return out, i + 1
        while True:
            key, i = parse_item(toks, i)
            if toks[i:i + 1] != [("punct", ":")]:
                raise DiagError("expected : in map")
            val, i = parse_item(toks, i + 1)
            if isinstance(key, (list, dict)):
                raise DiagError("map key must be a scalar")
            if key in out:
                raise DiagError(f"duplicate map key {key!r}")
            out[key] = val
            sep = toks[i:i + 1]
            if sep == [("punct", ",")]:
                i += 1
            elif sep == [("punct", "}")]:
                return out, i + 1
            else:
                raise DiagError("expected , or } in map")
    raise DiagError(f"unexpected token {tok!r}")


def encode(value):
    return cbor2.dumps(value, canonical=True)


# ---------------------------------------------------------------------------
# Byte spans inside a transaction, to prove an output is a slice of it.
# ---------------------------------------------------------------------------

def _head(b, o):
    """(major type, argument or None when indefinite, offset after the head)."""
    ib = b[o]
    mt, ai = ib >> 5, ib & 31
    o += 1
    if ai < 24:
        return mt, ai, o
    if 24 <= ai <= 27:
        n = 1 << (ai - 24)
        return mt, int.from_bytes(b[o:o + n], "big"), o + n
    if ai == 31:
        return mt, None, o
    raise ValueError(f"unsupported initial byte {ib:#04x} at {o - 1}")


def item_end(b, o):
    """Offset just after the data item that starts at o."""
    mt, arg, o = _head(b, o)
    if mt in (0, 1, 7):
        return o
    if mt in (2, 3):
        if arg is not None:
            return o + arg
        while b[o] != 0xFF:
            o = item_end(b, o)
        return o + 1
    if mt == 6:
        return item_end(b, o)
    count = None if arg is None else arg * (2 if mt == 5 else 1)
    if count is None:
        while b[o] != 0xFF:
            o = item_end(b, o)
        return o + 1
    for _ in range(count):
        o = item_end(b, o)
    return o


def children(b, o):
    """Spans of the elements of the array or map item that starts at o."""
    mt, arg, o = _head(b, o)
    assert mt in (4, 5), "not an array or a map"
    out = []
    n = None if arg is None else arg * (2 if mt == 5 else 1)
    while (len(out) < n) if n is not None else (b[o] != 0xFF):
        end = item_end(b, o)
        out.append((o, end))
        o = end
    return out


def body_outputs(body):
    """(blake2b-256 of the body, [(start, end) of every output in it])."""
    kids = children(body, 0)
    for (ks, ke), (vs, ve) in zip(kids[0::2], kids[1::2]):
        if cbor2.loads(body[ks:ke]) == 1:
            return hashlib.blake2b(body, digest_size=32).digest(), children(body, vs)
    raise ValueError("the transaction body has no outputs (key 1)")


def walk(value, path=()):
    """Every (path, node) of a decoded value, the value itself first."""
    yield path, value
    if isinstance(value, dict):
        for k, v in value.items():
            yield from walk(v, path + (k,))
    elif isinstance(value, list):
        for i, v in enumerate(value):
            yield from walk(v, path + (i,))


def at(value, pointer_text):
    """The node a JSON pointer names."""
    for part in pointer_text.split("/")[1:]:
        part = part.replace("~1", "/").replace("~0", "~")
        value = value[int(part)] if isinstance(value, list) else value[part]
    return value


# ---------------------------------------------------------------------------
# Where two decoded values differ, as JSON pointers.
# ---------------------------------------------------------------------------

def pointer(path):
    return "".join("/" + str(p).replace("~", "~0").replace("/", "~1") for p in path)


def differences(a, b, path=()):
    if type(a) is not type(b):
        return [pointer(path)]
    if isinstance(a, dict):
        out = []
        for k in sorted(set(a) | set(b), key=str):
            if k in a and k in b:
                out += differences(a[k], b[k], path + (k,))
            else:
                out.append(pointer(path + (k,)))
        return out
    if isinstance(a, list):
        if len(a) != len(b):
            return [pointer(path)]
        out = []
        for i, (x, y) in enumerate(zip(a, b)):
            out += differences(x, y, path + (i,))
        return out
    return [] if a == b else [pointer(path)]


# ---------------------------------------------------------------------------
# The validator: `cddl` (the Ruby reference tool) from the pinned nixpkgs.
# A report is a verdict only when the tool says so; a crash, a schema it
# cannot read or an unknown rule is an error, never a rejection.
# ---------------------------------------------------------------------------

NOISE = re.compile(r"warning:|^You can add |^\*\*\* Unused rule ")


def clean(report):
    return "\n".join(l for l in report.splitlines() if not NOISE.search(l)).strip()


def detail(report):
    """The validator's own words: the report without the echo of the value."""
    start = report.find("CDDL validation failure (")
    if start < 0:
        return report
    end = report.find("):\n", start)
    return report[:start] + (report[end + 3:] if end >= 0 else "")


def union_of(rule):
    """The union a decoder would use for an example of this rule, or None."""
    if rule == "acquisition" or rule.endswith("-request"):
        return "request"
    if rule.endswith("-answer"):
        return "answer"
    if rule.endswith("-refusal"):
        return "refusal"
    return None


class Validator:
    def __init__(self, schema_text):
        self.schema_text = schema_text
        exe = shutil.which("cddl")
        if exe is None:
            raise SystemExit("check-cddl: no `cddl` on PATH (run tools/check-cddl.sh)")
        # The tool needs the `base64` gem, which Ruby 3.4 no longer bundles.
        env_root = os.path.dirname(os.path.dirname(exe))
        libs = glob.glob(os.path.join(env_root, "lib/ruby/gems/*/gems/base64-*/lib"))
        self.env = dict(os.environ)
        if libs:
            self.env["RUBYLIB"] = libs[0]
        self.tmp = tempfile.mkdtemp(prefix="check-cddl-")

    def verdict(self, rule, cbor_bytes):
        """Return ("accept"|"reject"|"error", report)."""
        key = f"{os.getpid()}-{id(cbor_bytes)}-{rule}"
        schema_path = os.path.join(self.tmp, key + ".cddl")
        data_path = os.path.join(self.tmp, key + ".cbor")
        with open(schema_path, "w") as f:
            f.write(f"seam-root = {rule}\n{self.schema_text}")
        with open(data_path, "wb") as f:
            f.write(cbor_bytes)
        run = subprocess.run(
            ["cddl", schema_path, "validate", data_path],
            capture_output=True, text=True, env=self.env,
        )
        report = clean(run.stdout + "\n" + run.stderr)
        failed = "CDDL validation failure" in report
        if run.returncode == 0 and not failed:
            return "accept", report
        if run.returncode == 1 and failed:
            return "reject", report
        return "error", f"validator exit {run.returncode}: {report[:400]}"


# ---------------------------------------------------------------------------
# The check.
# ---------------------------------------------------------------------------

ENTRY_KEYS_VALID = {"path", "rule", "expect", "about"}
ENTRY_KEYS_INVALID = {"path", "rule", "expect", "base", "change", "reason", "changed-at", "error-contains"}
SLICE_KEYS = {"example", "entry", "of", "transaction", "output"}
ID_KEYS = {"example", "at", "of", "transaction"}
MANIFEST_KEYS = {"version", "top-level-rules", "slices", "transaction-ids", "examples"}
UNIONS = ("request", "answer", "refusal")
RULE = re.compile(r"[a-z][a-z0-9-]*$")


def transaction_at(answer, index):
    """The transaction at an index of a transactions answer's value: a version-one entry
    is the transaction itself, a version-two entry is `["found", transaction]`."""
    entry = answer["value"][index]
    if isinstance(entry, list):
        if entry[0] != "found":
            raise ValueError(f"entry {index} is not a found transaction")
        entry = entry[1]
    return entry


def union_members(schema_text, union):
    """The alternatives of a union rule, in the order written."""
    m = re.search(rf"^{union} =[ \t]*\n?((?:(?!\n[ \t]*\n).)*)", schema_text, re.M | re.S)
    if not m:
        return []
    body = "\n".join(line.partition(";")[0] for line in m.group(1).splitlines())
    return [name.strip() for name in body.split("/") if name.strip()]


def named_as_member(schema_text, union):
    """Rules whose name says they belong to the union."""
    suffix = {"request": r"(?:[a-z0-9-]+-request|acquisition)", "answer": r"[a-z0-9-]+-answer", "refusal": r"[a-z0-9-]+-refusal"}[union]
    return re.findall(rf"^({suffix}) =", schema_text, re.M)


def rule_bodies(code):
    """Every rule of the schema (comments already removed) -> the text after its `=`."""
    heads = list(re.finditer(r"^([a-z][a-z0-9-]*)[ \t]*=", code, re.M))
    return {
        m.group(1): code[m.end(): heads[i + 1].start() if i + 1 < len(heads) else len(code)]
        for i, m in enumerate(heads)
    }


def literal_choices(rules, name, seen=()):
    """The text literals a rule chooses between, following rules that are themselves
    choices of literals. Returns (set of literals, problems)."""
    if name in seen or name not in rules:
        return set(), [f"rule {name} is not a choice of text literals the census can read"]
    literals, problems = set(), []
    for alt in (a.strip() for a in rules[name].split("/")):
        if re.fullmatch(r'"[^"]*"', alt):
            literals.add(alt[1:-1])
        elif RULE.match(alt):
            sub, probs = literal_choices(rules, alt, seen + (name,))
            literals |= sub
            problems += probs
        else:
            problems.append(f"rule {name} has the alternative {alt!r}, which is neither a text literal nor a rule")
    return literals, problems


def evidence_census_inputs(rules, answers):
    """The evidence kinds of the schema and, for each, the answer rules that admit it.

    The kinds are those of the `evidence-kind` rule. An answer rule admits the kinds of
    the evidence rule its `witness` array holds, read from that rule's `kind` field.
    Returns (kinds, admitting answer rules by kind, problems)."""
    kinds, problems = literal_choices(rules, "evidence-kind")
    admitted = {k: set() for k in kinds}
    for answer in answers:
        m = re.search(r'"witness"[ \t]*:[ \t]*\[\+[ \t]*([a-z][a-z0-9-]*)[ \t]*\]', rules.get(answer, ""))
        if not m:
            continue
        kind_field = re.search(r'"kind"[ \t]*:[ \t]*([^,\n]+?)[ \t]*,', rules.get(m.group(1), ""))
        if not kind_field:
            problems.append(f"{answer} carries {m.group(1)} evidence, whose `kind` field the census cannot read")
            continue
        field = kind_field.group(1)
        found, probs = ({field[1:-1]}, []) if re.fullmatch(r'"[^"]*"', field) else literal_choices(rules, field)
        problems += probs
        for kind in found:
            admitted.setdefault(kind, set()).add(answer)
    return kinds, admitted, problems


def check_root(root, write):
    """Check one version directory. Returns 1 when anything failed, else 0."""
    ex = os.path.join(root, "examples")
    failures = []

    def fail(msg):
        failures.append(msg)
        print(f"FAIL  {msg}")

    with open(os.path.join(root, "seam.cddl")) as f:
        schema_text = f.read()
    with open(os.path.join(ex, "manifest.json")) as f:
        manifest = json.load(f)

    if write:
        n = 0
        for diag in sorted(glob.glob(os.path.join(ex, "*", "*.diag"))):
            with open(diag) as f:
                data = encode(parse_diag(f.read()))
            with open(diag[: -len(".diag")] + ".cbor", "wb") as f:
                f.write(data)
            n += 1
        print(f"wrote {n} .cbor files from their .diag renderings")
        return 0

    # --- manifest shape -----------------------------------------------------
    entries = manifest.get("examples", [])
    top_level = manifest.get("top-level-rules", [])
    slices = manifest.get("slices", [])
    id_refs = manifest.get("transaction-ids", [])
    version = manifest.get("version")
    named = re.fullmatch(r"v([0-9]+)", os.path.basename(root))
    keys = MANIFEST_KEYS | ({"state-reads"} if version == 2 else set())
    if version not in (1, 2) or (named and int(named.group(1)) != version) or set(manifest) != keys:
        fail(f"manifest: version 1 or 2, the version of its directory, and keys exactly {sorted(keys)}")
    by_path = {}
    for e in entries:
        p = e.get("path", "?")
        if p in by_path:
            fail(f"manifest: duplicate entry {p}")
        by_path[p] = e
        want = ENTRY_KEYS_VALID if e.get("expect") == "accept" else ENTRY_KEYS_INVALID
        if e.get("expect") not in ("accept", "reject") or set(e) != want:
            fail(f"manifest: {p}: expect must be accept or reject and the keys exactly {sorted(want)}")
            continue
        if not RULE.match(str(e["rule"])):
            fail(f"manifest: {p}: bad rule name {e['rule']!r}")
        words = ["about"] if e["expect"] == "accept" else ["change", "reason", "error-contains"]
        for key in words:
            if not (isinstance(e[key], str) and e[key].strip()):
                fail(f"manifest: {p}: {key} must be a non-empty string")
        if e["expect"] == "reject":
            if not (isinstance(e["base"], str) and isinstance(e["changed-at"], list) and e["changed-at"]
                    and all(isinstance(x, str) for x in e["changed-at"])):
                fail(f"manifest: {p}: base is a path and changed-at a non-empty list of JSON pointers")
        prefix = "valid/" if e["expect"] == "accept" else "invalid/"
        if not (p.startswith(prefix) and p.endswith(".cbor") and p.count("/") == 1):
            fail(f"manifest: {p}: an {e['expect']} example lives at {prefix}NAME.cbor")
    if not entries:
        fail("manifest: no examples")

    # --- files against the manifest ----------------------------------------
    expected = {"manifest.json"}
    for p in by_path:
        expected |= {p, p[: -len(".cbor")] + ".diag"}
    actual = set()
    for dirpath, _dirs, files in os.walk(ex):
        for name in files:
            actual.add(os.path.relpath(os.path.join(dirpath, name), ex))
    for extra in sorted(actual - expected):
        fail(f"file {extra} is not in the manifest")
    for missing in sorted(expected - actual):
        fail(f"manifest names {missing}, which does not exist")

    # --- the rendering and the binary are the same bytes -------------------
    decoded = {}
    for p in sorted(by_path):
        cbor_path = os.path.join(ex, p)
        diag_path = cbor_path[: -len(".cbor")] + ".diag"
        if not (os.path.exists(cbor_path) and os.path.exists(diag_path)):
            continue
        with open(cbor_path, "rb") as f:
            raw = f.read()
        try:
            with open(diag_path) as f:
                rendered = parse_diag(f.read())
        except DiagError as err:
            fail(f"{p}: rendering does not parse: {err}")
            continue
        if encode(rendered) != raw:
            fail(f"{p}: rendering and binary differ (the rendering encodes to {encode(rendered).hex()[:60]}..., the binary is {raw.hex()[:60]}...)")
            continue
        try:
            decoded[p] = (raw, cbor2.loads(raw))
        except Exception as err:  # not well-formed CBOR
            fail(f"{p}: binary does not decode: {err}")

    # --- validator verdicts: the example's rule and its union, in parallel --
    validator = Validator(schema_text)
    print(f"validator: {shutil.which('cddl')} (RUBYLIB={validator.env.get('RUBYLIB', 'unset')})")
    todo = sorted(p for p in decoded
                  if p in by_path and set(by_path[p]) in (ENTRY_KEYS_VALID, ENTRY_KEYS_INVALID) and RULE.match(str(by_path[p]["rule"])))
    jobs = []
    for p in todo:
        jobs.append((p, by_path[p]["rule"]))
        u = union_of(by_path[p]["rule"])
        if u is not None:
            jobs.append((p, u))
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(2, (os.cpu_count() or 2))) as pool:
        results = dict(zip(jobs, pool.map(lambda j: validator.verdict(j[1], decoded[j[0]][0]), jobs)))

    def verdict_of(p):
        """Verdict through the example's own rule, or "disagree"/"error"."""
        e = by_path[p]
        own, report = results[(p, e["rule"])]
        u = union_of(e["rule"])
        if u is None:
            return own, report, None
        via, via_report = results[(p, u)]
        if own == "error" or via == "error":
            return "error", f"{e['rule']}: {report} | {u}: {via_report}", u
        if own != via:
            return "disagree", f"{e['rule']} says {own} but the union {u} says {via}", u
        return own, report, u

    counts = {"accept": 0, "reject": 0}
    accepted = set()
    for p in todo:
        e = by_path[p]
        got, report, u = verdict_of(p)
        through = f"{e['rule']}+{u}" if u else e["rule"]
        label = f"{p:58} {through:44}"
        if got in ("error", "disagree"):
            fail(f"{p}: {got}: {report[:400]}")
            continue
        if got != e["expect"]:
            fail(f"{p}: declared {e['expect']}, validator says {got} for rule {through}: {report[:300]}")
            continue
        if e["expect"] == "accept":
            counts["accept"] += 1
            accepted.add(p)
            print(f"ok    {label} accepted")
            continue
        # a rejection: the right one?
        problems = []
        if e["error-contains"] not in detail(report):
            problems.append(f"validator report does not contain {e['error-contains']!r}: {detail(report)[:300]}")
        base = by_path.get(e["base"])
        if base is None or base["expect"] != "accept":
            problems.append(f"base {e['base']} is not a valid entry of the manifest")
        elif e["base"] not in decoded:
            problems.append(f"base {e['base']} is unreadable")
        else:
            if base["rule"] != e["rule"]:
                problems.append(f"rule {e['rule']} differs from the rule {base['rule']} of {e['base']}")
            seen = differences(decoded[e["base"]][1], decoded[p][1])
            if not seen:
                problems.append(f"identical to {e['base']}")
            elif sorted(seen) != sorted(e["changed-at"]):
                problems.append(f"differs from {e['base']} at {sorted(seen)}, manifest says {sorted(e['changed-at'])}")
        if problems:
            for pr in problems:
                fail(f"{p}: {pr}")
            continue
        counts["reject"] += 1
        print(f"ok    {label} rejected, changes {' '.join(e['changed-at'])} of {e['base']}")

    # --- transactions of the corpus: ids and outputs ------------------------
    bodies = {}   # blake2b-256 of a body -> (body, output spans)
    for p in sorted(accepted):
        for _path, node in walk(decoded[p][1]):
            if isinstance(node, dict) and isinstance(node.get("body"), bytes):
                try:
                    txid, spans = body_outputs(node["body"])
                except Exception as err:
                    fail(f"{p}: a transaction body that does not read as a body: {err!r}")
                    continue
                bodies[txid] = (node["body"], spans)
    named = 0
    for p in sorted(accepted):
        for path, node in walk(decoded[p][1]):
            if isinstance(node, dict) and set(node) == {"input", "output"}:
                txid, index = node["input"].get("tx-id"), node["input"].get("index")
                if txid in bodies:
                    body, spans = bodies[txid]
                    named += 1
                    if index >= len(spans) or node["output"] != body[spans[index][0]:spans[index][1]]:
                        fail(f"{p}: output entry at {pointer(path)} names transaction {txid.hex()[:16]}... output {index} but is not that slice of its body")
    for sl in slices:
        if set(sl) != SLICE_KEYS:
            fail(f"manifest: a slice names exactly {sorted(SLICE_KEYS)}: {sl}")
            continue
        ep, tp = sl["example"], sl["of"]
        if ep not in accepted or tp not in accepted:
            fail(f"slice {ep} of {tp}: both must be accepted examples")
            continue
        try:
            entry = decoded[ep][1]["value"][sl["entry"]]
            body = transaction_at(decoded[tp][1], sl["transaction"])["body"]
            txid, spans = body_outputs(body)
            start, end = spans[sl["output"]]
            ok_bytes = entry["output"] == body[start:end]
            ok_input = entry["input"] == {"tx-id": txid, "index": sl["output"]}
        except Exception as err:
            fail(f"slice {ep}[{sl['entry']}] of {tp}[{sl['transaction']}]: unreadable: {err!r}")
            continue
        if not ok_bytes:
            fail(f"slice {ep}[{sl['entry']}]: the output is not bytes {start}..{end} (output {sl['output']}) of the body of {tp}[{sl['transaction']}]")
        elif not ok_input:
            fail(f"slice {ep}[{sl['entry']}]: its input is not (blake2b-256 of the transaction body {txid.hex()}, {sl['output']})")
        else:
            print(f"ok    slice {ep}[{sl['entry']}] = bytes {start}..{end} of the body of {tp}[{sl['transaction']}], output {sl['output']}, input id {txid.hex()[:16]}...")
    if not slices:
        fail("manifest: no slices: no output is shown to be a slice of a transaction")
    for ref in id_refs:
        if set(ref) != ID_KEYS:
            fail(f"manifest: a transaction id reference names exactly {sorted(ID_KEYS)}: {ref}")
            continue
        ep, tp = ref["example"], ref["of"]
        if ep not in accepted or tp not in accepted:
            fail(f"transaction id {ep}{ref['at']}: {ep} and {tp} must be accepted examples")
            continue
        try:
            found = at(decoded[ep][1], ref["at"])
            txid, _spans = body_outputs(transaction_at(decoded[tp][1], ref["transaction"])["body"])
        except Exception as err:
            fail(f"transaction id {ep}{ref['at']}: unreadable: {err!r}")
            continue
        if found != txid:
            fail(f"transaction id {ep}{ref['at']} is {found.hex() if isinstance(found, bytes) else found!r}, not the blake2b-256 of the body of {tp}[{ref['transaction']}] ({txid.hex()})")
        else:
            print(f"ok    id {ep}{ref['at']} = blake2b-256 of the body of {tp}[{ref['transaction']}]")
    if not id_refs:
        fail("manifest: no transaction ids: no id is shown to be the hash of a body")

    # --- coverage: quantify over the alternatives of the unions ------------
    # The census reads each union where it is defined, so a rule is defined
    # once: a type or group augmentation would add alternatives it cannot see.
    code = "\n".join(line.partition(";")[0] for line in schema_text.splitlines())
    for m in re.finditer(r"^[ \t]*([A-Za-z_@][A-Za-z0-9_.@$-]*)[ \t]*(//=|/=)", code, re.M):
        fail(f"seam.cddl augments the rule {m.group(1)} with {m.group(2)}: each rule is defined once, so that the coverage census reads every alternative")
    rules_with_example = {by_path[p]["rule"] for p in accepted}
    members = {}
    for union in UNIONS:
        members[union] = union_members(schema_text, union)
        if not members[union]:
            fail(f"coverage: no alternative found for the union {union} in seam.cddl (the extraction is blind)")
        for rule in named_as_member(schema_text, union):
            if rule not in members[union]:
                fail(f"coverage: rule {rule} is named as a {union} but is not an alternative of the union {union}")
        for rule in members[union]:
            if rule not in rules_with_example:
                fail(f"coverage: no accepted example for the {union} alternative {rule}")
    if not top_level:
        fail("manifest: top-level-rules is empty")
    covered = rules_with_example | {union_of(r) for r in rules_with_example}
    for rule in top_level:
        if rule not in covered:
            fail(f"coverage: no accepted example for the top-level rule {rule}")

    # --- coverage: quantify over the evidence kinds -------------------------
    # Every kind of the `evidence-kind` rule must be listed by the profile of a valid
    # session AND appear as the `kind` of an evidence object in the witness of a valid
    # answer whose operation admits it. The kinds and the admitting answers are read
    # from the schema, so a kind added without examples fails here.
    kinds, admitted, problems = evidence_census_inputs(rule_bodies(code), members["answer"])
    for pr in problems:
        fail(f"coverage: {pr}")
    if not kinds:
        fail("coverage: no evidence kind found in seam.cddl (the extraction is blind)")
    in_profile = {k: [] for k in kinds}
    in_witness = {k: [] for k in kinds}
    for p in sorted(accepted):
        rule, value = by_path[p]["rule"], decoded[p][1]
        profile = value.get("profile") if rule == "session" and isinstance(value, dict) else \
            value.get("value") if rule == "profile-answer" and isinstance(value, dict) else None
        if isinstance(profile, dict):
            for k in profile.get("evidence", []):
                in_profile.setdefault(k, []).append(p)
        if isinstance(value, dict) and isinstance(value.get("witness"), list):
            for item in value["witness"]:
                k = item.get("kind") if isinstance(item, dict) else None
                if k in in_witness and rule in admitted.get(k, ()):
                    in_witness[k].append(p)
    for k in sorted(kinds):
        if not admitted.get(k):
            fail(f"coverage: no answer rule admits the evidence kind {k}")
        if not in_profile[k]:
            fail(f"coverage: no valid session or profile answer lists the evidence kind {k}")
        if not in_witness[k]:
            fail(f"coverage: no valid answer carries a witness of the evidence kind {k} (answers admitting it: {', '.join(sorted(admitted.get(k, ()))) or 'none'})")
    holder = "session profile(s)" if version == 1 else "profile answer(s)"
    for k in sorted(kinds):
        print(f"ok    evidence kind {k:24} in {len(in_profile[k])} {holder}, {len(in_witness[k])} answer witness(es)")

    if version == 2:
        census_points(manifest, schema_text, members, accepted, by_path, decoded, fail)
        derived_mutants(manifest, accepted, by_path, decoded, validator, fail)

    shutil.rmtree(validator.tmp, ignore_errors=True)
    print(
        f"{counts['accept']} valid accepted, {counts['reject']} invalid rejected, {len(slices)} output slices and "
        f"{len(id_refs)} transaction ids proved, {named} output entries checked against their transactions; "
        f"{len(members['request'])} request, {len(members['answer'])} answer and {len(members['refusal'])} refusal alternatives covered; "
        f"{len(kinds)} evidence kinds checked; {len(failures)} failure(s)"
    )
    return 1 if failures else 0


# The refusals of version two: no refusal for a session that ended, none for a
# point that never existed beyond `unavailable-point`.
V2_REFUSALS = {"unavailable-point", "wrong-network", "not-covered", "unavailable"}


def keys_anywhere(value):
    """Every map key and every text value of a decoded example."""
    for _path, node in walk(value):
        if isinstance(node, dict):
            yield from (k for k in node if isinstance(k, str))
        elif isinstance(node, str):
            yield node


def census_points(manifest, schema_text, members, accepted, by_path, decoded, fail):
    """Version two: which reads name a point, and what an answer states about it.

    The operations are read from the schema (the request union and `operation-name`),
    the state reads from the manifest; the census compares the two and then reads every
    valid example, so a request, an answer or a witness that breaks the rule fails by name."""
    code = "\n".join(line.partition(";")[0] for line in schema_text.splitlines())
    rules = rule_bodies(code)

    def operation_of(rule):
        m = re.search(r'"operation"[ \t]*:[ \t]*"([a-z-]+)"', rules.get(rule, ""))
        return m.group(1) if m else None

    declared = set(manifest["state-reads"])
    operations = {operation_of(r) for r in members["request"]}
    if None in operations or len(operations) != len(members["request"]):
        fail("census: each request rule names one operation, and no two rules name the same")
    named, problems = literal_choices(rules, "operation-name")
    for pr in problems:
        fail(f"census: {pr}")
    if named != operations:
        fail(f"census: operation-name {sorted(named)} differs from the operations of the request rules {sorted(operations - {None})}")
    if {operation_of(r) for r in members["answer"]} != operations:
        fail("census: the answer rules and the request rules name different operations")
    if not declared <= operations:
        fail(f"census: the manifest declares state reads {sorted(declared - operations)} that are no operation of the schema")
    reads_at = {operation_of(r) for r in members["request"] if re.search(r'"at"[ \t]*:', rules[r])}
    if reads_at != declared:
        fail(f"census: the request rules that hold `at` are {sorted(reads_at)}, the manifest declares the state reads {sorted(declared)}")
    for r in members["request"]:
        if not re.search(r'"network"[ \t]*:[ \t]*network\b', rules[r]):
            fail(f"census: the request rule {r} does not hold `network`")
    for r in members["answer"]:
        for key in ("network", "at"):
            if not re.search(rf'"{key}"[ \t]*:', rules[r]):
                fail(f"census: the answer rule {r} does not hold `{key}`")

    seen = {"request": {}, "answer": {}}
    refusals = set()
    for p in sorted(accepted):
        rule, value = by_path[p]["rule"], decoded[p][1]
        for key in keys_anywhere(value):
            if key in ("session-id", "binding", "acquire", "session-ended"):
                fail(f"{p}: a valid example holds {key!r}: the format has no session")
        if not isinstance(value, dict):
            continue
        if "refusal" in value:
            refusals.add(value["refusal"])
            continue
        op = value.get("operation")
        kind = "request" if rule.endswith("-request") else "answer" if rule.endswith("-answer") else None
        if kind is None:
            continue
        state_read = op in declared
        if kind == "request" and "network" not in value:
            fail(f"{p}: a request without `network`")
        if kind == "answer" and not ("network" in value and "at" in value):
            fail(f"{p}: an answer must hold `network` and `at`")
        if kind == "request" and ("at" in value) != state_read:
            fail(f"{p}: {'a state read must' if state_read else 'an archive or provider read must not'} hold `at`")
        if state_read and "at" in value:
            seen[kind].setdefault(op, set()).add(value["at"][0])
        if "witness" in value and not (state_read and value.get("at", [""])[0] == "point"):
            fail(f"{p}: a witness on an answer that does not name a point")
    for kind in ("request", "answer"):
        for op in sorted(declared):
            if op not in seen[kind]:
                fail(f"coverage: no valid {kind} example of the state read {op}")
        forms = set().union(*seen[kind].values()) if seen[kind] else set()
        if forms != {"point", "tip"}:
            fail(f"coverage: the valid state-read {kind} examples name {sorted(forms)}, they must show both a point and the tip")
    if refusals != V2_REFUSALS:
        fail(f"census: the valid refusals are {sorted(refusals)}, version two has {sorted(V2_REFUSALS)}")
    print(f"ok    points census: {len(declared)} state reads name a point or the tip, {len(operations) - len(declared)} reads name none; "
          f"every request and every answer names its network; witnesses only at a named point")


def without(value, key):
    return {k: v for k, v in value.items() if k != key}


def derived_mutants(manifest, accepted, by_path, decoded, validator, fail):
    """Version two: every request and answer rule must reject what it must not accept.

    A listed invalid example binds one rule. This binds every rule: from each valid request
    and answer example the check derives the records the format forbids and requires the
    example's own rule and its union to reject each. A rule that stops requiring `network`,
    stops requiring or naming `at`, accepts a point that is not a point or the tip, accepts
    a witness at the tip, or takes a key its class excludes, fails here by the example and
    the mutation, whether or not an example lists that case.

    * every request and every answer without `network`;
    * every answer without `at`, every state-read request without `at`, and each with `at`
      naming "latest";
    * every archive or provider request with an `at`;
    * every answer that holds a witness, with `at` replaced by the tip."""
    declared = set(manifest["state-reads"])
    jobs = []
    for p in sorted(accepted):
        rule, value = by_path[p]["rule"], decoded[p][1]
        kind = "request" if rule.endswith("-request") else "answer" if rule.endswith("-answer") else None
        if kind is None or not isinstance(value, dict):
            continue
        state_read = value.get("operation") in declared
        jobs.append((p, rule, kind, "without network", without(value, "network")))
        if kind == "answer" or state_read:
            jobs.append((p, rule, kind, "without at", without(value, "at")))
            jobs.append((p, rule, kind, 'with at "latest"', {**value, "at": ["latest"]}))
        else:
            jobs.append((p, rule, kind, "with at", {**value, "at": ["tip"]}))
        if "witness" in value:
            jobs.append((p, rule, kind, "with a witness at the tip", {**value, "at": ["tip"]}))
    for kind in ("request", "answer"):
        for op in sorted(declared):
            if not any(j[2] == kind and by_path[j[0]]["rule"].startswith(op + "-") for j in jobs):
                fail(f"coverage: no valid {kind} example of the state read {op} to derive mutants from")

    def run(job):
        p, rule, kind, what, mutant = job
        data = encode(mutant)
        return job, validator.verdict(rule, data), validator.verdict(kind, data)

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(2, (os.cpu_count() or 2))) as pool:
        outcomes = list(pool.map(run, jobs))
    bad = 0
    for (p, rule, kind, what, _mutant), (own, own_report), (via, via_report) in outcomes:
        for name, verdict, report in ((rule, own, own_report), (kind, via, via_report)):
            if verdict != "reject":
                bad += 1
                fail(f"derived: {p} {what}: rule {name} says {verdict} ({report[:200]}), it must reject")
    print(f"ok    derived mutants: {len(jobs)} records the format forbids, from the valid requests and answers, rejected by their rule and their union"
          if not bad else f"derived mutants: {bad} verdict(s) wrong of {len(jobs)} records")


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--root", help="check this one directory (default: contracts/seam/v1 and contracts/seam/v2)")
    ap.add_argument("--write", action="store_true", help="regenerate each .cbor from its .diag")
    args = ap.parse_args()
    roots = [os.path.abspath(args.root)] if args.root else [
        os.path.abspath(os.path.join(here, "..", "contracts", "seam", v)) for v in ("v1", "v2")]
    status = 0
    for root in roots:
        if len(roots) > 1:
            print(f"== {os.path.relpath(root, os.path.join(here, '..'))}")
        status |= check_root(root, args.write)
    return status


if __name__ == "__main__":
    sys.exit(main())
