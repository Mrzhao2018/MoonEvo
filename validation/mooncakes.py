"""Exercise the package README with a local archive or a real registry install."""
import argparse
import math
from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]


def run(cwd, *args):
    return subprocess.check_output(args, cwd=cwd).decode("utf-8", errors="replace").strip()


def metadata(path):
    manifest = (path / "moon.mod").read_text(encoding="utf-8")
    return tuple(re.search(rf'^{key}\s*=\s*"([^"]+)"', manifest, re.M)[1]
                 for key in ("name", "version"))


def extract_library(destination, name, version):
    run(ROOT, "moon", "package")
    archive = ROOT / "_build" / "publish" / (name.replace("/", "-") + "-" + version + ".zip")
    tracked = run(ROOT, "git", "ls-files").splitlines()
    expected = {p for p in tracked if "/" not in p and p.endswith(".mbt")}
    expected.update({"moon.mod", "moon.pkg", "pkg.generated.mbti", "README.mbt.md",
                     "LICENSE", "NOTICE", "third_party/moonbitlang-core/LICENSE",
                     "third_party/moonbitlang-core/NOTICE"})
    with ZipFile(archive) as package:
        files = package.namelist()
        if set(files) != expected or len(files) != len(expected):
            raise ValueError(f"Unexpected package contents: {set(files) ^ expected}")
        for filename in files:
            if package.read(filename) != (ROOT / filename).read_bytes():
                raise ValueError(f"Archive mismatch: {filename}")
        package.extractall(destination)
    print(f"Verified {len(files)} files in {archive.name}")


def verify(folder, registry):
    name, version = metadata(ROOT)
    spec = f"{name}@{version}"
    client = folder / "client"
    client.mkdir()
    if registry:
        # No workspace, local path dependency or checkout in the client.
        (client / "moon.mod").write_text('name = "local/pair_check"\n', encoding="utf-8")
        run(client, "moon", "update")
        run(client, "moon", "add", spec)
        library = client / ".mooncakes" / name
    else:
        library = folder / "library"
        extract_library(library, name, version)
    if metadata(library) != (name, version):
        raise ValueError(f"Module identity mismatch for {spec}")
    guide = (library / "README.mbt.md").read_text(encoding="utf-8")
    manifest, imports, program = re.findall(r"```text\n(.*?)```", guide, re.S)
    if f"moon add {spec}\n" not in guide:
        raise ValueError("The guide does not install this module version")
    if not registry:
        (client / "moon.mod").write_text(manifest + f'import {{ "{spec}", }}\n', encoding="utf-8")
        run(folder, "moon", "work", "init", "library", "client")
    (client / "moon.pkg").write_text(imports, encoding="utf-8")
    (client / "main.mbt").write_text(program, encoding="utf-8")
    for target in ("wasm-gc", "native"):
        output = run(client, "moon", "run", ".", "--target", target)
        rmse = float(output.splitlines()[-1])
        if not math.isclose(rmse, 0.2, rel_tol=0, abs_tol=1e-12):
            raise ValueError(f"Unexpected separation RMSE: {rmse}")
        print(f"{spec} {target}: separation RMSE = {rmse} m")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", action="store_true", help="install the published version via moon add")
    with TemporaryDirectory(prefix="moonevo-client-") as temp:
        verify(Path(temp), parser.parse_args().registry)
