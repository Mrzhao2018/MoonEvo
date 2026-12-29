"""Fetch selected, checksum-pinned CSVs from MILUV v1 three-robot flights."""
import hashlib
import io
import json
from pathlib import Path
import zipfile


DEFAULT = "default_3_random_0"
CATALOG = json.loads(Path(__file__).with_name("miluv_catalog.json").read_text(encoding="utf8"))
FLIGHTS = CATALOG["flights"]
MAX_BYTES = {"mocap": 8 << 20, "uwb_range": 16 << 20, "height": 1 << 20}


def anchors(flight):
    """Vicon coordinates in metres. '0b' and '2b' have their own surveys."""
    layout = FLIGHTS[flight]["layout"]
    return {int(i): tuple(p) for i, p in CATALOG["layouts"][layout].items()}


class Archive(io.RawIOBase):
    def __init__(self, flight=DEFAULT):
        import requests
        from urllib3.util.retry import Retry
        record = FLIGHTS[flight]
        self.size = record["size"]
        self.url = "https://ndownloader.figshare.com/files/" + str(record["id"])
        self.session = requests.Session()
        retry = Retry(total=3, backoff_factor=1, status_forcelist=(429, 500, 502, 503, 504))
        self.session.mount("https://", requests.adapters.HTTPAdapter(max_retries=retry))
        self.start = self.pos = 0
        self.data = b""

    def close(self):
        self.session.close()
        super().close()

    def tell(self):
        return self.pos

    def seekable(self):
        return True

    def seek(self, offset, whence=0):
        self.pos = [0, self.pos, self.size][whence] + offset
        if self.pos < 0:
            raise OSError("negative offset")
        return self.pos

    def prefetch(self, start, stop):
        if not 0 <= start < stop <= self.size or stop - start > (40 << 20):
            raise ValueError("unexpected MILUV ZIP range")
        span = f"{start}-{stop-1}"
        headers = {"Range": f"bytes={span}", "Accept-Encoding": "identity"}
        with self.session.get(self.url, headers=headers, stream=True, timeout=60) as response:
            response.raise_for_status()
            if response.status_code != 206 or response.headers.get("Content-Range") != f"bytes {span}/{self.size}":
                raise OSError("unexpected range")
            data = response.content
        if len(data) != stop - start:
            raise OSError("incomplete read")
        self.start, self.data = start, data

    def read(self, n=-1):
        end = self.size if n < 0 else min(self.size, self.pos + n)
        if end <= self.pos:
            return b""
        if self.pos < self.start or end > self.start + len(self.data):
            # Include the ZIP64 locator with the end-of-directory record.
            self.prefetch(max(0, self.pos - 128) if end == self.size else self.pos, end)
        result = self.data[self.pos-self.start:end-self.start]
        self.pos = end
        return result


def _fetch(root, flight, names):
    paths = {}
    missing = []
    for robot, members in FLIGHTS[flight]["sha256"].items():
        paths[robot] = {}
        for name in names:
            digest = members[name]
            path = root / flight / robot / (name + ".csv")
            paths[robot][name] = path
            limit = MAX_BYTES[name]
            if not path.exists():
                missing.append((path, digest, limit))
            elif path.stat().st_size > limit or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
                raise ValueError(f"unexpected data in {path}")
    if missing:
        with Archive(flight) as archive, zipfile.ZipFile(archive) as z:
            for path, digest, limit in missing:
                entry = z.getinfo(path.relative_to(root).as_posix())
                if entry.file_size > limit or entry.compress_size > limit:
                    raise ValueError(f"unexpected CSV size for {entry.filename}")
                # Fetch the header and the compressed member in one request.
                start = entry.header_offset
                archive.prefetch(start, min(archive.size, start + entry.compress_size + 512))
                data = z.read(entry)  # zipfile also checks the member CRC.
                if hashlib.sha256(data).hexdigest() != digest:
                    raise ValueError(f"unexpected MILUV revision for {entry.filename}")
                path.parent.mkdir(parents=True, exist_ok=True)
                with path.open("xb") as stream:
                    stream.write(data)
    return paths


def fetch(root, flight=DEFAULT):
    paths = _fetch(root, flight, ("mocap",))
    return {k: members["mocap"] for k, members in paths.items()}


def fetch_sensors(root, flight=DEFAULT):
    """Return active UWB and height CSV paths, without accessing motion capture."""
    return _fetch(root, flight, ("uwb_range", "height"))


if __name__ == "__main__":
    import sys
    fetch(Path(sys.argv[1]))
