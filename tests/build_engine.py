"""Build the checkout in a temporary directory for linked CPU integration tests."""

from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess


def build_engine(root, output):
    root, output = Path(root), Path(output)
    objects = output / "obj"
    objects.mkdir(parents=True, exist_ok=True)
    compiler = Path(os.environ["CC65_BIN"]) / "cl65" if "CC65_BIN" in os.environ else Path(shutil.which("cl65") or "cl65")
    flags = ["-O"]
    for option in re.findall(r"--disable-opt,(\w+)", (root / "makefile").read_text()):
        # The official cc65 build used for these tests does not expose this
        # historical optimizer name. All other checkout flags remain intact.
        if option != "OptStackOps":
            flags.extend(["-Wc", "--disable-opt," + option])
    sources = sorted((root / "src").glob("*.c")) + sorted((root / "src/cx16").glob("*.c"))
    sources += [root / "src/main.s"]
    sources += sorted((root / "src").glob("*.a65")) + sorted((root / "src/cx16").glob("*.a65"))
    environment = dict(os.environ)
    if compiler.is_file():
        environment["CC65_HOME"] = str(compiler.resolve().parent.parent)

    def run(command, log):
        result = subprocess.run([str(value) for value in command], cwd=root, env=environment,
                                text=True, capture_output=True)
        log.write_text(result.stdout + result.stderr)
        if result.returncode:
            raise AssertionError(f"Build failed ({log.name}):\n{result.stdout}{result.stderr}")

    def compile_source(source):
        obj = objects / (source.stem + ".o")
        command = [compiler, "-t", "cx16", "-c", "-o", obj]
        if source.suffix.lower() == ".c":
            command += flags
        if source.name == "main.s":
            command += ["-g"]  # Export private labels to the debug map; no code change.
        command += [source]
        run(command, output / (source.stem + ".log"))
        return obj

    with ThreadPoolExecutor(max_workers=4) as executor:
        compiled = list(executor.map(compile_source, sources))
    libraries = sorted((root / "src").glob("*.lib")) + sorted((root / "src/cx16").glob("*.lib"))
    run([compiler, "-t", "cx16", "-o", output / "agi.cx16", *compiled, *libraries,
         "-C", root / "cx16-bank.cfg", "--mapfile", output / "agi.map",
         "-Ln", output / "agi.lbl", "-Wl", "--dbgfile," + str(output / "agi.dbg")],
        output / "link.log")
    (output / "build_report.json").write_text(json.dumps({
        "source_sha256": {path.name: hashlib.sha256(path.read_bytes()).hexdigest()
                          for path in (root / "src").iterdir() if path.is_file()},
        "cflags": flags, "assembler_debug_symbols": True,
    }, indent=2) + "\n")
    return output
