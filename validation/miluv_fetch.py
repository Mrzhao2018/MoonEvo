"""Extract only verified trajectory members of MILUV default_3_random_0."""
import io
from pathlib import Path
import zipfile


SIZE = 3231673980
URL = "https://ndownloader.figshare.com/files/52291625"


class Archive(io.RawIOBase):
    def __init__(self):
        import requests
        self.session = requests.Session()
        self.start = self.pos = 0
        self.data = b""

    def tell(self):
        return self.pos

    def seekable(self):
        return True

    def seek(self, offset, whence=0):
        self.pos = [0, self.pos, SIZE][whence] + offset
        if self.pos < 0:
            raise OSError("negative offset")
        return self.pos

    def read(self, n=-1):
        end = SIZE if n < 0 else min(SIZE, self.pos+n)
        if end <= self.pos:
            return b""
        if self.pos < self.start or end > self.start + len(self.data):
            self.start = max(0, self.pos - 512) if end == SIZE else self.pos
            stop = min(SIZE, max(end, self.start+131072))
            if stop-self.start > 16*1024*1024:
                raise ValueError("unexpected large read")
            headers = {"Range": f"bytes={self.start}-{stop-1}"}
            with self.session.get(URL, headers=headers, stream=True, timeout=40) as response:
                response.raise_for_status()
                if response.headers.get("Content-Range") != f"bytes {self.start}-{stop-1}/{SIZE}":
                    raise OSError("unexpected range")
                self.data = response.content
            if len(self.data) != stop-self.start:
                raise OSError("incomplete read")
        result = self.data[self.pos-self.start:end-self.start]
        self.pos = end
        return result


CHECKSUMS = {
    "ifo001": "8a10d8b53e415241a55a6480e0a28bd229eaa79785a34f8288afea0ee6a8c819",
    "ifo002": "af1e2c4db675a94e8454a4faffe97e58fa6c82e36f415f316a5e7a1095fa39f1",
    "ifo003": "b0cf166e9e78b647edabb5d82f8fe433ceda57a1b32e09c191aa57be9041ada2",
}


def fetch(root):
    import hashlib
    paths = {k: root / "default_3_random_0" / k / "mocap.csv" for k in CHECKSUMS}
    if not all(p.exists() for p in paths.values()):
        with zipfile.ZipFile(Archive()) as z:
            for k, path in paths.items():
                if path.exists():
                    continue
                entry = z.getinfo(path.relative_to(root).as_posix())
                if entry.file_size > 2_000_000:
                    raise ValueError("unexpected CSV size")
                data = z.read(entry)
                if hashlib.sha256(data).hexdigest() != CHECKSUMS[k]:
                    raise ValueError("unexpected MILUV revision")
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
    for k, path in paths.items():
        if hashlib.sha256(path.read_bytes()).hexdigest() != CHECKSUMS[k]:
            raise ValueError(f"unexpected data in {path}")
    return paths


if __name__ == "__main__":
    import sys
    fetch(Path(sys.argv[1]))
