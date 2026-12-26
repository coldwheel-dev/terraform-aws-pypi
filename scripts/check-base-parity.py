#!/usr/bin/env python3
"""Check that the wrapper passes through every input and output of the pinned base module unchanged.

Usage: scripts/check-base-parity.py WRAPPER_DOCS.json BASE_DOCS.json WRAPPER_DIR BASE_DIR
The JSON files come from `terraform-docs json` of this module and of the base module that `terraform init` downloaded
(make parity). Fails when an input or output is missing, has another type, description, validation or sensitive flag,
or a default differs where the wrapper doesn't mean it to.
"""

import json
import re
import sys
from pathlib import Path

# Defaults the wrapper changes on purpose (README, "Defaults that differ")
INTENDED_DEFAULTS = {
    "name": "coldwheel",
    "auth_enabled": True,
    "upstream_enabled": True,
    "upstream_cooldown_days": 7,
}


def blocks(module_dir: str, kind: str) -> dict:
    """Source of every `variable` or `output` block of a module, by name."""
    source = "\n".join(p.read_text() for p in sorted(Path(module_dir).glob("*.tf")))
    return dict(re.findall(rf'^{kind} "(\w+)" {{\n(.*?)^}}', source, re.M | re.S))


def rules(block: str) -> list:
    """What terraform-docs leaves out: validations and the sensitive, nullable and ephemeral flags."""
    found = re.findall(r"^  validation \{\n.*?^  \}", block, re.M | re.S)
    found += re.findall(r"^  (?:sensitive|nullable|ephemeral)\s*=.*$", block, re.M)
    return sorted(" ".join(f.split()) for f in found)


def main(wrapper_path: str, base_path: str, wrapper_dir: str, base_dir: str) -> int:
    wrapper, base = (json.load(open(p)) for p in (wrapper_path, base_path))
    errors = []

    for kind in ("variable", "output"):
        w_blocks, b_blocks = blocks(wrapper_dir, kind), blocks(base_dir, kind)
        for name in sorted(w_blocks.keys() & b_blocks.keys()):
            if rules(w_blocks[name]) != rules(b_blocks[name]):
                errors.append(
                    f"{kind} {name}: validation or sensitive/nullable differs from the base module"
                )

    w_versions, b_versions = (
        {r["name"]: r["version"] for r in m["requirements"]} for m in (wrapper, base)
    )
    for name, version in w_versions.items():
        if version != b_versions.get(name):
            errors.append(
                f"versions.tf: {name} {version}, base has {b_versions.get(name)}"
            )

    w_inputs = {i["name"]: i for i in wrapper["inputs"]}
    b_inputs = {i["name"]: i for i in base["inputs"]}
    for name in sorted(b_inputs.keys() - w_inputs.keys()):
        errors.append(f"input {name}: in the base module, missing in variables.tf")
    for name in sorted(w_inputs.keys() - b_inputs.keys()):
        errors.append(f"input {name}: not an input of the base module")
    for name in sorted(w_inputs.keys() & b_inputs.keys()):
        w, b = w_inputs[name], b_inputs[name]
        if w["type"] != b["type"]:
            errors.append(f"input {name}: type {w['type']!r}, base has {b['type']!r}")
        if w["description"] != b["description"]:
            errors.append(f"input {name}: description differs from the base module")
        if name not in INTENDED_DEFAULTS and w["default"] != b["default"]:
            errors.append(
                f"input {name}: default {w['default']!r}, base has {b['default']!r}"
            )
        if name in INTENDED_DEFAULTS and w["default"] != INTENDED_DEFAULTS[name]:
            errors.append(
                f"input {name}: default {w['default']!r}, the wrapper promises {INTENDED_DEFAULTS[name]!r}"
            )

    w_outputs = {o["name"]: o for o in wrapper["outputs"]}
    b_outputs = {o["name"]: o for o in base["outputs"]}
    for name in sorted(b_outputs.keys() - w_outputs.keys()):
        errors.append(f"output {name}: in the base module, missing in outputs.tf")
    for name in sorted(w_outputs.keys() - b_outputs.keys()):
        errors.append(f"output {name}: not an output of the base module")
    for name in sorted(w_outputs.keys() & b_outputs.keys()):
        if w_outputs[name]["description"] != b_outputs[name]["description"]:
            errors.append(f"output {name}: description differs from the base module")

    # Every input must reach the base module as `<name> = var.<name>`
    source = (Path(wrapper_dir) / "main.tf").read_text()
    passed = set(re.findall(r"^\s*(\w+)\s*=\s*var\.(\w+)\s*$", source, re.M))
    for name in sorted(b_inputs):
        if (name, name) not in passed:
            errors.append(
                f"input {name}: not passed as `{name} = var.{name}` in main.tf"
            )
    w_output_blocks = blocks(wrapper_dir, "output")
    for name in sorted(b_outputs.keys() & w_output_blocks.keys()):
        if not re.search(
            rf"^  value\s*=\s*module\.pypi\.{name}\s*$", w_output_blocks[name], re.M
        ):
            errors.append(
                f"output {name}: not `value = module.pypi.{name}` in outputs.tf"
            )

    for e in errors:
        print(f"ERROR {e}")
    print(
        f"{len(b_inputs)} inputs, {len(b_outputs)} outputs checked: "
        + ("OK" if not errors else f"{len(errors)} problem(s)")
    )
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:5]))
