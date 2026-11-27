#!/usr/bin/env python3
"""Validate Flash's asset/style pipeline without launching OTC or executing Lua.

Usage: python3 client/flash-assets/validate.py [--client-root PATH]

This reads the indentation structure needed for properties, widget instances,
state overrides and style inheritance. It is not an OTUI runtime: anchors,
Lua expression values and combinations of simultaneous state predicates are
outside its scope. Each declared state rectangle is checked independently.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass, field
from pathlib import Path
import re
import shutil
import subprocess
import sys

from PIL import Image


@dataclass
class Property:
    value: str
    path: Path
    line: int

    def location(self):
        return f"{self.path}:{self.line}"


@dataclass
class Node:
    title: str
    path: Path
    line: int
    indent: int
    properties: dict[str, Property] = field(default_factory=dict)
    children: list[Node] = field(default_factory=list)

    def declaration(self):
        return re.fullmatch(r"([\w-]+)\s*<\s*([\w-]+)", self.title)


def parse(path):
    root = Node("root", path, 0, -1)
    stack = [root]
    lines = path.read_text().splitlines()
    index = 0
    while index < len(lines):
        raw = lines[index]
        index += 1
        title = raw.strip()
        if not title or title.startswith("//") or title.startswith("#"):
            continue
        if "\t" in raw[:len(raw) - len(raw.lstrip())]:
            raise ValueError(f"{path}:{index}: indentation contains a tab")
        indent = len(raw) - len(raw.lstrip())
        while stack[-1].indent >= indent:
            stack.pop()
        if ":" in title:
            key, value = title.split(":", 1)
            value = value.strip()
            if value:
                line = index
                if value == "|":
                    body = []
                    while index < len(lines):
                        candidate = lines[index]
                        level = len(candidate) - len(candidate.lstrip())
                        if candidate.strip() and level <= indent:
                            break
                        body.append(candidate)
                        index += 1
                    value = "\n".join(body)
                stack[-1].properties[key] = Property(value, path, line)
                continue
            title = key
        node = Node(title, path, index, indent)
        stack[-1].children.append(node)
        stack.append(node)
    return root


def walk(node):
    yield node
    for child in node.children:
        yield from walk(child)


class Validator:
    def __init__(self, root):
        self.root = root
        self.mobile = root / "layouts/mobile"
        self.errors = []
        self.dimensions = {}
        self.counts = {"references": 0, "clips": 0, "callbacks": 0, "contracts": 0}
        self.styles = {}
        self.cache = {}

    def image(self, prop):
        value = prop.value.strip().strip("\"'")
        if value in ("", "none", "nil"):
            return None
        relative = Path(value.lstrip("/"))
        names = [relative] if relative.suffix else [relative.with_suffix(".png")]
        # OTC's selected layout shadows data/images at the same resource path.
        candidates = [directory / name for directory in [self.mobile, self.root / "data"] for name in names]
        if not value.startswith("/"):
            candidates.insert(0, prop.path.parent / names[0])
        resolved = next((path for path in candidates if path.is_file()), None)
        if resolved is None:
            self.errors.append(f"{prop.location()}: missing image {value}")
        return resolved

    def decode(self, path):
        if path not in self.dimensions:
            try:
                with Image.open(path) as image:
                    image.load()  # Decode pixel data, not only the PNG header.
                    self.dimensions[path] = image.size
            except Exception as error:
                self.errors.append(f"{path}: image decode failed: {error}")
                self.dimensions[path] = None
        return self.dimensions[path]

    def prototype(self, name, seen=()):
        if name in self.cache:
            return self.cache[name]
        if name not in self.styles:
            return {}, {}  # Native widgets and Lua-defined base classes.
        if name in seen:
            raise ValueError(f"Style inheritance cycle: {' -> '.join((*seen, name))}")
        result = self.effective(self.styles[name], (*seen, name))
        self.cache[name] = result
        return result

    def effective(self, node, seen=()):
        declaration = node.declaration()
        parent = declaration.group(2) if declaration else node.title
        base_props, base_states = self.prototype(parent, seen)
        props = {**base_props, **node.properties}
        states = {state: dict(values) for state, values in base_states.items()}
        for child in node.children:
            if child.title.startswith("$"):
                states[child.title] = {**states.get(child.title, {}), **child.properties}
        return props, states

    def clip(self, props, context):
        for kind in ("image", "icon"):
            clip = props.get(f"{kind}-clip")
            source = props.get(f"{kind}-source") or (props.get("icon") if kind == "icon" else None)
            if not clip or not source:
                continue
            path = self.image(source)
            if not path:
                continue
            size = self.decode(path)
            if size is None:
                continue
            try:
                x, y, width, height = map(int, clip.value.split())
            except ValueError:
                self.errors.append(f"{clip.location()}: invalid {kind}-clip {clip.value!r}")
                continue
            self.counts["clips"] += 1
            if min(x, y) < 0 or min(width, height) <= 0 or x + width > size[0] or y + height > size[1]:
                self.errors.append(f"{clip.location()}: {context} {kind}-clip {clip.value} exceeds {path} ({size[0]} x {size[1]})")

    def run(self):
        mobile_files = sorted((self.mobile / "styles").glob("*.otui"))
        base_files = {path.name: path for path in (self.root / "data/styles").glob("*.otui")}
        documents = {path: parse(path) for path in [*base_files.values(), *mobile_files]}
        selected = {**base_files, **{path.name: path for path in mobile_files}}
        for filename, path in sorted(selected.items()):
            for node in documents[path].children:
                declaration = node.declaration()
                if declaration:
                    self.styles[declaration.group(1)] = node

        for path in mobile_files:
            contract = lambda tree: {node.declaration().group(1): node.declaration().group(2) for node in tree.children if node.declaration()}
            actual = contract(documents[path])
            expected = contract(documents[base_files[path.name]]) if path.name in base_files else {}
            for name, base in expected.items():
                if actual.get(name) != base:
                    self.errors.append(f"{path}: contract {name} < {base} is missing or changed to {actual.get(name)!r}")
            for name in actual.keys() - expected.keys() - {"FlashConsoleButton"}:
                self.errors.append(f"{path}: unexpected new style {name} < {actual[name]}")
            self.counts["contracts"] += len(expected)

        compiler = shutil.which("luac")
        if not compiler:
            self.errors.append("luac is unavailable; callback syntax was not checked")
        for path in mobile_files:
            for node in walk(documents[path]):
                for key, prop in node.properties.items():
                    if key in ("image-source", "icon-source", "icon"):
                        self.counts["references"] += 1
                        image = self.image(prop)
                        if image:
                            self.decode(image)
                    elif key.startswith("@on") and compiler:
                        # Compile separately; never execute module callbacks.
                        code = "return function(self, ...)\n" + prop.value + "\nend\n"
                        result = subprocess.run([compiler, "-p", "-"], input=code, text=True, capture_output=True)
                        self.counts["callbacks"] += 1
                        if result.returncode:
                            self.errors.append(f"{prop.location()}: {key} Lua syntax: {result.stderr.strip()}")
                if node.title == "root" or node.title.startswith("$") or node.title == "layout":
                    continue
                props, states = self.effective(node)
                self.clip(props, node.title)
                for state, overrides in states.items():
                    self.clip({**props, **overrides}, f"{node.title} {state}")

        # Also inspect supplied overrides that are consumed by inherited styles.
        for path in sorted((self.mobile / "images").rglob("*.png")):
            self.decode(path)
        if self.errors:
            for error in dict.fromkeys(self.errors):
                print("ERROR:", error, file=sys.stderr)
        print(f"Flash validation: {len(mobile_files)} styles, {self.counts['contracts']} preserved declarations, "
              f"{self.counts['references']} image/icon references, {len(self.dimensions)} decoded images, "
              f"{self.counts['clips']} inherited/state clip checks, {self.counts['callbacks']} Lua callbacks.")
        print("PASS" if not self.errors else f"FAIL ({len(set(self.errors))} problems)")
        return bool(self.errors)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client-root", type=Path, default=Path(__file__).resolve().parent.parent / "otcv8-dev-master")
    args = parser.parse_args()
    try:
        return Validator(args.client_root.resolve()).run()
    except (ValueError, OSError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
