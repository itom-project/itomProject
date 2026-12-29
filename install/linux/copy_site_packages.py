"""Copy Python packages and their dependencies to another site-packages folder.

Used by the Linux and macOS install script of itom (install/cmake/itom_install.cmake.in), if itom
is built with the Python of the externals (itomProject/3rdParty). It is executed with
this Python and copies the given distributions, including all their (non optional)
requirements, from its site-packages to the site-packages folder of the package.

Usage: python3 copy_site_packages.py <destination site-packages> <name> [<name> ...]
"""
import importlib.metadata as metadata
import re
import shutil
import sys
from pathlib import Path


def _normalize(name):
    return re.sub(r"[-_.]+", "-", name).lower()


def _requirement_names(dist):
    """Names of the requirements of a distribution, without optional extras."""
    names = []
    for req in dist.requires or []:
        name, _, marker = req.partition(";")
        if "extra" in marker:
            continue
        match = re.match(r"\s*([A-Za-z0-9][A-Za-z0-9._-]*)", name)
        if match:
            names.append(match.group(1))
    return names


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 1
    dest = Path(sys.argv[1])
    todo = list(sys.argv[2:])
    done = set()
    missing = []
    while todo:
        name = todo.pop()
        key = _normalize(name)
        if key in done:
            continue
        done.add(key)
        try:
            dist = metadata.distribution(name)
        except metadata.PackageNotFoundError:
            missing.append(name)
            continue
        todo.extend(_requirement_names(dist))
        for file in dist.files or []:
            src = Path(dist.locate_file(file))
            if not src.is_file() or "__pycache__" in src.parts or file.parts[0] == "..":
                continue
            target = dest / file
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, target)
    print(f"Copied {len(done) - len(missing)} Python distributions to {dest}")
    if missing:
        print("Not installed in the Python of the build: " + ", ".join(sorted(missing)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
