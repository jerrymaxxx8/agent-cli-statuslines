#!/usr/bin/env python3
"""Set or remove single-line keys in ~/.codex/config.toml without touching anything else.

usage:
  codex_toml.py set    CONFIG SECTION KEY VALUE   # VALUE is a TOML literal, e.g. true or ["-u", "x"]
  codex_toml.py remove CONFIG SECTION KEY         # drops the section too if it becomes empty
  codex_toml.py get    CONFIG SECTION KEY         # prints the current literal, exit 1 if absent

Only plain [section] tables and keys whose value fits on one line are handled.
If the key has a multi-line value, or the setting is written as a dotted key
or inline table, the script stops with exit code 3 and changes nothing.
"""
import re
import sys

HEADER = re.compile(r"^\s*(\[\[?)([^\[\]]+)\]\]?\s*(#.*)?$")


class Unsafe(Exception):
    pass


def section_bounds(lines, section):
    """Return (header_index, end_index) for [section], or None."""
    start = None
    for i, line in enumerate(lines):
        m = HEADER.match(line)
        if m:
            if start is not None:
                return start, i
            if m.group(1) == "[" and m.group(2).strip() == section:
                start = i
    return (start, len(lines)) if start is not None else None


def key_line(lines, bounds, key):
    pattern = re.compile(r"^\s*" + re.escape(key) + r"\s*=\s*(.*)$")
    for i in range(bounds[0] + 1, bounds[1]):
        m = pattern.match(lines[i])
        if m:
            value = m.group(1).strip()
            if value.count("[") != value.count("]") or value.count("{") != value.count("}") \
                    or value.startswith(('"""', "'''")):
                raise Unsafe(f"{key} spans several lines")
            return i, value
    return None


def check_dotted(lines, section, key):
    """Refuse when the same setting is written as a dotted key or an inline table."""
    first = section.split(".")[0]
    dotted = re.compile(r"^\s*(" + re.escape(section + "." + key) + r"|" + re.escape(first) + r")\s*=")
    for line in lines:
        if dotted.match(line):
            raise Unsafe(f"{section}.{key} is written as a dotted key or inline table")


def set_key(lines, section, key, value):
    check_dotted(lines, section, key)
    bounds = section_bounds(lines, section)
    entry = f"{key} = {value}\n"
    if bounds is None:
        if lines and not lines[-1].endswith("\n"):
            lines[-1] += "\n"
        if lines and lines[-1].strip():
            lines.append("\n")
        lines += [f"[{section}]\n", entry]
        return True
    found = key_line(lines, bounds, key)
    if found:
        i, current = found
        if current == value:
            return False
        lines[i] = entry
        return True
    insert = bounds[1]
    while insert - 1 > bounds[0] and not lines[insert - 1].strip():
        insert -= 1
    if insert > 0 and not lines[insert - 1].endswith("\n"):
        lines[insert - 1] += "\n"
    lines.insert(insert, entry)
    return True


def remove_key(lines, section, key):
    bounds = section_bounds(lines, section)
    if bounds is None:
        return False
    found = key_line(lines, bounds, key)
    if not found:
        return False
    del lines[found[0]]
    bounds = section_bounds(lines, section)
    body = [l for l in lines[bounds[0] + 1:bounds[1]] if l.strip() and not l.strip().startswith("#")]
    if not body:
        del lines[bounds[0]:bounds[1]]
        if bounds[0] == len(lines):
            while lines and not lines[-1].strip():
                lines.pop()
    return True


def main(argv):
    if len(argv) < 5 or argv[1] not in ("set", "remove", "get"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    action, path, section, key = argv[1:5]
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.readlines()
    except FileNotFoundError:
        lines = []
    try:
        if action == "get":
            bounds = section_bounds(lines, section)
            found = key_line(lines, bounds, key) if bounds else None
            if not found:
                return 1
            print(found[1])
            return 0
        if action == "set":
            if len(argv) != 6:
                return 2
            changed = set_key(lines, section, key, argv[5])
        else:
            changed = remove_key(lines, section, key)
    except Unsafe as e:
        print(f"error: {e}; edit {path} by hand", file=sys.stderr)
        return 3
    if changed:
        with open(path, "w", encoding="utf-8") as f:
            f.writelines(lines)
        print("changed")
    else:
        print("unchanged")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
