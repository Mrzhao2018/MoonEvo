"""Fetch selected, checksum-pinned CSVs from MILUV v1 default_3_random_0."""
import hashlib
import io
from pathlib import Path
import zipfile


SIZE = 3231673980
URL = "https://ndownloader.figshare.com/files/52291625"


class Archive(io.RawIOBase):
    def __init__(self):
        import requests
        from urllib3.util.retry import Retry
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


SENSOR_CHECKSUMS = {
    "ifo001": {
        "uwb_range": "a51e478dd532d9c71d9c935e1784c457838ecbe6d26b8107550009beaf39c0c0",
        "height": "b11993f1e86034ba0006cb46b47cd38e7fec4c27772e79d8afe6a2ba2d6bbaee",
    },
    "ifo002": {
        "uwb_range": "9fad37756da0a013d8f3ebc510308789877be77090cfdd88bc27a5059680420c",
        "height": "4d4a449cbcfac68d21fed1a8f665defb82502343bca754b8a824ed6518e924d2",
    },
    "ifo003": {
        "uwb_range": "eb78af3641f967f0bdbfdaff58dc652cea69202cc31f0dcda7416225d0e426e6",
        "height": "7b8e071c88f06e38ff4627de063a1b9a673407b90bdccefde9013cc3000ae2be",
    },
}
MAX_BYTES = {"mocap": 2_000_000, "uwb_range": 2_500_000, "height": 100_000}


def _fetch(root, checksums):
    paths = {}
    missing = []
    for robot, members in checksums.items():
        paths[robot] = {}
        for name, digest in members.items():
            path = root / "default_3_random_0" / robot / (name + ".csv")
            paths[robot][name] = path
            limit = MAX_BYTES[name]
            if not path.exists():
                missing.append((path, digest, limit))
            elif path.stat().st_size > limit or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
                raise ValueError(f"unexpected data in {path}")
    if missing:
        with Archive() as archive, zipfile.ZipFile(archive) as z:
            for path, digest, limit in missing:
                entry = z.getinfo(path.relative_to(root).as_posix())
                if entry.file_size > limit or entry.compress_size > limit:
                    raise ValueError(f"unexpected CSV size for {entry.filename}")
                data = z.read(entry)  # zipfile also checks the member CRC.
                if hashlib.sha256(data).hexdigest() != digest:
                    raise ValueError(f"unexpected MILUV revision for {entry.filename}")
                path.parent.mkdir(parents=True, exist_ok=True)
                with path.open("xb") as stream:
                    stream.write(data)
    return paths


def fetch(root):
    paths = _fetch(root, {k: {"mocap": digest} for k, digest in CHECKSUMS.items()})
    return {k: members["mocap"] for k, members in paths.items()}


def fetch_sensors(root):
    """Return active UWB and height CSV paths, without accessing motion capture."""
    return _fetch(root, SENSOR_CHECKSUMS)


if __name__ == "__main__":
    import sys
    fetch(Path(sys.argv[1]))
