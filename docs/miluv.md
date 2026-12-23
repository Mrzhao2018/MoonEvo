# MILUV 三机轨迹重建基准

数据来自 Shalaby 等人的 [MILUV v1](https://doi.org/10.25452/figshare.plus.28386041.v1)，许可 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。实验 default_3_random_0。仅提取 ifo001、ifo002、ifo003 的 mocap.csv。原始文件不入库。参考[开发套件](https://github.com/decargroup/miluv)的字段顺序，秒按十进制就近取整至纳秒，位置用米，四元数 xyzw。使用动捕刚体坐标系，不推断相机或机体外参。

## 复现

从仓库根目录在安装 validation/requirements.txt 的 Python 环境运行，首次联网下载还需 requests。输出目录须不存在。

~~~powershell
./scripts/check.ps1 -Out out/build-miluv
python -m pip install requests
python validation/miluv.py _build/native/release/build/cmd/moonevo.exe out/miluv-cache out/miluv-run
~~~

下载器通过 HTTP Range 读取 ZIP 目录和指定成员，核对 CRC 和各 CSV 的 SHA-256。也可将手动下载的三个文件放到 out/miluv-cache/default_3_random_0/ifo00N/mocap.csv 后离线运行。脚本写出转换数据、配置、MoonBit 报告、validation.json 及 compare/studio.html。

## 方法与边界

取 [15,45) 秒三机轨迹，各自保留每第 10 或 20 个样本，两组都从首个样本开始。以 ifo001 的 [16,44) 秒为轴，排除与任一保留样本重合的时刻。其余两台机器人的参考值从完整动捕序列插值。MoonEvo 禁用配准，位置线性插值、姿态 SLERP，端点最大跨度 300 ms。独立使用 NumPy 和 SciPy 复算每机位置、三对相对位置及角度，逐帧检查时间戳和数值，绝对与相对容差均为 1e-8。

| 降采样步长 | 共同评估时刻 | 全队位置 RMSE | ifo001 → ifo002 相对位置 RMSE | 同一机对旋转 RMSE |
|---|---:|---:|---:|---:|
| 10 | 2517 | 2.030 mm | 23.722 mm | 0.771° |
| 20 | 2517 | 3.078 mm | 34.310 mm | 1.124° |

全队按 7551 个位置样本等权。两组使用同一段飞行，仅衡量降采样后重建轨迹的偏差，不能解释为独立定位算法的精度、控制误差或四领机编队验证。
