#!/usr/bin/env python3
"""Test both generators against exact analyzer versions in clean packages.

Analyzer 14 needs Dart 3.13; older analyzers need Dart 3.12. With no arguments,
the versions that work with the current SDK are tested.
"""

import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile


def default_versions():
    output = subprocess.run(
        ["dart", "--version"], check=True, capture_output=True, text=True
    )
    match = re.search(r"(\d+)\.(\d+)", output.stdout + output.stderr)
    if tuple(map(int, match.groups())) >= (3, 13):
        return ["14.3.0", "14.7.0"]
    return ["10.0.0", "11.0.0", "12.1.0", "13.3.0"]


def test_version(version):
    repository = pathlib.Path(__file__).resolve().parent.parent
    for name in ("autoequal_gen", "equatable_gen"):
        with tempfile.TemporaryDirectory(prefix=f"{name}_compatibility_") as folder:
            root = pathlib.Path(folder)
            shutil.copytree(repository / name / "test", root / "test")
            spec = {
                "name": f"{name}_compatibility_test",
                "publish_to": "none",
                "environment": {"sdk": ">=3.9.0 <4.0.0"},
                "dependencies": {
                    name: {"path": str(repository / name)},
                    "analyzer": version,
                    "build_runner": "^2.11.1",
                    "build_test": "^3.5.4",
                    "generator_test": "^0.6.0",
                    "equatable": "^2.0.5",
                    "test": "^1.24.9",
                },
            }
            (root / "pubspec.yaml").write_text(json.dumps(spec), encoding="utf-8")
            subprocess.run(["dart", "pub", "get"], cwd=root, check=True)
            dependencies = json.loads(
                subprocess.check_output(
                    ["dart", "pub", "deps", "--json"], cwd=root, text=True
                )
            )
            actual = next(
                package["version"]
                for package in dependencies["packages"]
                if package["name"] == "analyzer"
            )
            if actual != version:
                raise RuntimeError(f"Expected analyzer {version}, resolved {actual}")
            print(f"Testing {name} with analyzer {actual}", flush=True)
            subprocess.run(["dart", "test"], cwd=root, check=True)


def main():
    for version in sys.argv[1:] or default_versions():
        test_version(version)


if __name__ == "__main__":
    main()
