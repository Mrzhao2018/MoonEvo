"""Compare Studio's KITTI 00 diagnostics with NumPy/SciPy on the pose suite cache."""
import json
from pathlib import Path
import subprocess
import sys

import numpy as np
from scipy.spatial.transform import Rotation
from pose_suite import obtain


def main(cache):
    cache.mkdir(parents=True, exist_ok=True)
    paths = [obtain(cache, "KITTI_00_"+name+".txt") for name in ("gt","ORB")]
    node = """
const fs=require('node:fs')
const run=require('./browser/engine.js')
const wasm=fs.readFileSync('_build/wasm-gc/release/build/browser/browser.wasm')
const [reference,estimate]=process.argv.slice(1).map(f=>fs.readFileSync(f,'utf8'))
run(wasm,{reference,estimate,format:'kitti',alignment:'sim3',rotation:'yes'}).then(r=>{
  if(r.error)throw Error(r.error)
  console.log(JSON.stringify({axes:r.residuals.sim3,ratios:r.travel,tf:r.summary.alignment.transforms.sim3}))
})
"""
    result = json.loads(subprocess.check_output(["node", "-e", node, *paths]))
    a, b = [np.loadtxt(p).reshape(-1,3,4) for p in paths]
    tf = result["tf"]
    def xyz(row):
        return [row[k] for k in "xyz"]
    mat = np.array([xyz(row) for row in tf["r"]])
    delta = b[:,:,3] @ mat.T * tf["scale"] + xyz(tf["t"]) - a[:,:,3]
    rot = Rotation.from_matrix(a[:,:,:3]).inv()*Rotation.from_matrix(mat)*Rotation.from_matrix(b[:,:,:3])
    for col, expected in enumerate([delta, rot.as_rotvec(degrees=True)]):
        values = np.asarray(result["axes"])[:,col]
        np.testing.assert_allclose(values, expected, rtol=0, atol=1e-8)
        print("max component delta", ("m","deg")[col], np.max(np.abs(values-expected)))
    for k in (1,10,20,50,100):
        lengths = [np.convolve(np.linalg.norm(np.diff(x[:,:,3],axis=0),axis=1),np.ones(k),"valid")
                   for x in (a,b)]
        expected = np.full(len(lengths[0]), np.nan)
        np.divide(lengths[1], lengths[0], out=expected, where=lengths[0]>=.001)
        ratios = result["ratios"][str(k)]
        assert ratios[:k] == [None]*k
        values = np.asarray(ratios[k:], dtype=float)
        np.testing.assert_allclose(values, expected, rtol=0, atol=1e-8)
        print(k, "intervals, max ratio delta", np.nanmax(np.abs(values-expected)))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
