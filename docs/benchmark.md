# MoonEvo 与 evo 1.38.0 对照实验

[下载交互页后离线打开](benchmark.html) · [公开轨迹结果](suite-accuracy.json) · [时间关联](suite-sync.json) · [多机结果](suite-fleet.json) · [双方计时](suite-runs.csv) · [常规 CLI](suite-eval.csv)

## 相同位姿对，计算结果差多少

7 组估计与参考轨迹，12,989 对位姿。逐样本比较 82 组误差序列，共 155,050 个数值。最大平移差为 9.36 × 10⁻¹³ m，最大旋转差为 8.53 × 10⁻¹⁴ °。两者都在 1e-8 的绝对容差内。这里测量两个实现的一致性，不能据此断言哪一个实现更接近真实运动。

下表为 MoonEvo 的平移 APE 和旋转 APE 均方根误差，evo 在所列位数上结果相同。尺度作用于估计轨迹的位置。

| 输入 | 配对 / 估计 | SE(3) 平移 m | Sim(3) 平移 m | Sim(3) 尺度 | SE(3) 旋转 ° |
|---|---:|---:|---:|---:|---:|
| TUM fr2 desk · ORB | 2174 / 2893 | 0.008119 | 0.006123 | 0.996970 | 0.9890 |
| TUM fr2 desk · 单目关键帧 | 118 / 157 | 0.939049 | 0.007729 | 2.228022 | 0.8991 |
| TUM fr1 xyz · RGB-D SLAM | 785 / 788 | 0.013470 | 0.013389 | 1.008001 | 2.0577 |
| TUM fr1 xyz · 单目关键帧 | 32 / 32 | 0.024302 | 0.009755 | 1.105622 | 2.3718 |
| EuRoC V1_02 | 798 / 807 | 0.091727 | 0.083841 | 0.979698 | 2.7168 |
| KITTI 00 · ORB | 4541 / 4541 | 1.303450 | 0.937709 | 1.004698 | 0.7563 |
| KITTI 00 · S-PTAM | 4541 / 4541 | 3.738488 | 3.635294 | 1.004527 | 1.7255 |

fr2 desk 单目关键帧允许估计尺度后，位置 RMSE 从 939 mm 降至 7.73 mm。若任务需要验证绝对尺度，应同时保留 SE(3) 结果。所有配准都在同一批点上拟合和评估。未额外标定机体与相机外参，这些数字只用于实现对照。

**输入处理**　从 [evo 固定提交的测试数据](https://github.com/MichaelGrupp/evo/tree/d50976ebc62cbcc8c962b1137ac02fb7e903b914/test/data) 取样并检查 SHA-256。使用 evo 读取源格式，KITTI 按行配对，其余由 evo 在 10 ms 内关联。SciPy 统一转换旋转矩阵为单位四元数，再将配对序号和位姿写成双方共用的 TUM 文本。因此没有测试 MoonEvo 原生读取 KITTI 或 EuRoC 源格式。参见 [evo 格式说明](https://github.com/MichaelGrupp/evo/wiki/Formats)。

**指标**　对原始、SE(3)、Sim(3) 三种情况分别比较平移 APE 和旋转角 APE。用未经配准的位姿计算间隔 1、10、50 个配对帧的平移和旋转角 RPE，取所有重叠窗口，逐一核对窗口终点、误差和 RMSE。32 帧的序列缺少两项 50 帧结果。Sim(3) 尺度另用 1e-10 绝对与相对容差核对。新增 API 为 fit_similarity、rotation_error_deg 和 rotation_rpe_deg，基准通过 bench --accuracy 调用。此后常规 eval 和 Studio 也已接入 [Sim(3) 与旋转指标](studio-guide.md#尺度和旋转误差)。

## 单独验证时间关联

从相同的秒时间戳减去公共原点、舍入到纳秒并去重。以估计时刻查询参考序列，容差为 10 ms，按输入行号核对配对集合。五组时间序列的 3,903 对结果完全一致。fr2 desk 参考时间有一个重复，EuRoC 估计时间有四个重复，后者在精度测试中保留了 evo 的 798 对，去重后剩 794 对。MoonEvo 直接解析时要求同一机器人的时间戳严格递增。

在独立冲突测试中，1 ms 和 3 ms 的请求都靠近 0 ms。evo 允许复用最近的参考帧，得到 4 对。MoonEvo 按序消费参考帧，得到 3 对。输入稀疏或采样率不同时，先核对覆盖率和配对集合再比较 RMSE。

## 多机器人验证

双机合成数据上，分别配准后两台的位置 RMSE 都接近零。将两机点集拼接后交给 evo 做一次整体配准，与 MoonEvo 的共享配准结果一致，每台偏差 0.10 m。MoonEvo 测得间距偏差 0.20 m，与合成设定相符。

[MILUV 三机动捕](miluv.md) 使用 2,517 个留出时刻和两种降采样步长。MoonEvo 直接评估，另一侧通过 SciPy 插值并构造 A⁻¹B 相对轨迹，再用 evo APE 检查每机位置及三组机间平移、旋转。两档共 45,306 个值，最大平移差 5.07 × 10⁻¹⁵ m，最大角度差 5.39 × 10⁻¹⁴ °。这里比较经适配后的数值，未测多机速度，也未将动捕重建误差解释为飞控误差。

## 同机性能

| 帧数 | MoonEvo 总耗时 | evo 总耗时 | 耗时比 evo / MoonEvo | 峰值工作集 MiB，MoonEvo / evo |
|---|---:|---:|---:|---:|
| 1 万 | 0.098 s | 1.955 s | 19.93 | 14.9 / 72.9 |
| 10 万 | 0.449 s | 9.184 s | 20.43 | 66.1 / 209.1 |
| 100 万 | 4.018 s | 77.500 s | 19.29 | 575.6 / 1547.7 |

本轮使用 [ccddc0f](https://github.com/Mrzhao2018/MoonEvo/commit/ccddc0f) 的原生 Release 构建。沿用[预配对协议](evo-benchmark.md)，同一台 Windows 11 x64、Ryzen 7 5800H、MoonBit Native Release、Python 3.10.20、NumPy 2.2.6、SciPy 1.15.3。50 Hz 合成 TUM 文件，固定种子 20261223。每档三轮，第一轮和第三轮先运行 MoonEvo，第二轮先运行 evo，每次均启动独立进程。不清缓存，不绑核。两边都读取和构建位姿，计算原始平移 APE、相邻帧平移 RPE、刚体配准后平移 APE 及统计。没有计入轨迹生成和绘图。

百万帧三轮总耗时范围为 3.84–4.12 s 和 77.25–77.91 s。准备阶段中位数为 2.657 s 和 42.627 s，计算为 1.330 s 和 33.332 s。各项独立取中位数。总时间还包括启动和导入，短任务尤其敏感。1 万及 10 万帧对比逐样本值，百万帧只核对帧数和三项 RMSE。结果不能外推到其他硬件、长期运行的 Python 服务、旋转及 Sim(3) 或真实数据全流程。

常规 MoonEvo eval --no-samples 另含关联、诊断和报告。相同输入另测三轮，百万帧中位数为 9.071 s、934.0 MiB。此项不参与上表速度比。

## 本轮复核

[上轮记录](https://github.com/Mrzhao2018/MoonEvo/blob/f1753ef/docs/benchmark.md)中，百万帧总耗时为 3.75 s 和 80.91 s，比值 21.58。本轮 MoonEvo 总耗时增加，evo 总耗时下降，两个比值来自不同批次。两次 MoonEvo 计时区间有重叠，尚不能归因为代码变更。

用本轮构建重新生成的七组位姿、时间关联与多机结果和仓库中三份 JSON 一致。[公开数据回归记录](https://github.com/Mrzhao2018/MoonEvo/actions/runs/51328614006) 还覆盖了从 KITTI 和 EuRoC 源格式到离线回放的流程。该流程保留 KITTI 行号和 EuRoC 实际时间，区别于上面的预配对测试。

## Windows 复现

从仓库根目录运行。输出目录应为新目录。性能测试期间避免并行运行重负载。首次获取公开数据需要网络，缓存齐备后可离线复测。

~~~powershell
moon update
./scripts/check.ps1 -Out out/build-suite
python -m pip install -r validation/requirements.txt requests
$bench = '_build/native/release/build/bench/bench.exe'
$cli = '_build/native/release/build/cmd/cmd.exe'
python validation/evo_perf.py out/perf 3 10000 100000 1000000
python validation/evo_report.py out/perf 3
python validation/pose_suite.py $bench out/suite-cache out/pose
python validation/sync_suite.py $cli out/suite-cache out/sync
python validation/fleet_suite.py $cli out/miluv-cache out/fleet
python validation/benchmark_page.py out/perf out/pose out/fleet out/sync out/benchmark.html
~~~

CI 用 1,000 帧合成输入检查数值路径，并在 Edge 离线验证仓库中的交互页。常规 CI 不断言性能，也不下载轨迹数据。另有[公开数据回归](compatibility.md#公开数据回归)验证固定版本的真实样本。
