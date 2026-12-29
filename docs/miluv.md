# MILUV 三机定位与轨迹重建基准

**[直接在 Studio 中对比独立定位与协同定位](https://mrzhao2018.github.io/MoonEvo/#miluv)** · [回放样本与署名](../examples/miluv/README.md) · [基准实测记录](miluv-localization.json)

跨场景结果见 [15 次三机飞行复核](miluv-suite.md)，包括原案例的更长时段、不同锚点布局、测距不足和单机误差上升的情况。

数据来自 Shalaby 等人的 [MILUV v1](https://doi.org/10.25452/figshare.plus.28386041.v1)，许可 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。取 `default_3_random_0` 的 ifo001、ifo002、ifo003。下文的定位实验从传感器计算估计轨迹，后两项实验从动捕生成测试输入。在线 Studio 内嵌重采样后的动捕位置和两份离线定位结果。原始日志不入库。

### 看懂回放

在首页或案例库打开 **MILUV 三机实飞**。默认进入下文的 28 秒片段，点 **切换飞行** 可查看[全部 15 场与可靠性诊断](studio-guide.md#v12-在线预览--多场景与可靠性诊断)。浏览器的两个独立 MoonBit 计算任务在原始坐标系评分，再由 MoonBit 复核诊断条件与共同时间轴。预览不会替换导入区的文件。点击图下方的定位方法可在常规工作台继续分析，或下载包含两次实验的项目文件。

- 点选飞机，查看该时刻的三维位置误差。偏差图以动捕位置为中心，按世界系 X、Y 轴画出两份估计的水平偏移，高度偏差为共用测高值减动捕高度。图标只标位置，不表示真实姿态。
- 切换到 **机间距离** 查看三个机对。**实际距离** 列出动捕距离与两种估计距离，曲线显示间距误差的绝对值。**改善最多** 和 **变差最多** 按当前序列两种误差之差定位，所有差值在舍入前计算。
- 拖动时间轴或点击曲线可定位帧。左右方向键逐帧移动，按住 Shift 每次跳 10 帧。播放时在相邻观测间插值绘制标记，读数、指标与导出始终使用原评估帧。

## 加入机间测距，三机定位能改善多少

两组都使用固定锚点的超宽带（UWB）测距和测高仪。Anchors 逐机求解，Cooperative 在此基础上加入机间测距，三机联合求解。每组都用 **280 个共同时间戳**，在原始世界系下直接与动捕对照。全部 840 个位置和 840 个机对间距均有效。

| RMSE，单位 cm | Anchors | Cooperative | 降幅 |
|---|---:|---:|---:|
| **全队三维位置** | **15.75** | **12.33** | **21.73%** |
| ifo001 | 13.46 | 9.13 | 32.18% |
| ifo002 | 17.55 | 12.45 | 29.10% |
| ifo003 | 15.97 | 14.76 | 7.60% |
| **全部机对间距** | **13.53** | **6.73** | **50.29%** |
| ifo001 与 ifo002 | 12.30 | 7.28 | 40.83% |
| ifo001 与 ifo003 | 14.13 | 6.59 | 53.38% |
| ifo002 与 ifo003 | 14.09 | 6.28 | 55.43% |

每个时刻先求三架机的位置均方误差，或三个机对的间距均方误差，再对全部时刻取平均并开方。间距误差是两个机体中心的估计距离减去动捕距离，不等同于天线之间的测距残差。按未舍入数值计算降幅。[完整结果](miluv-localization.json)中，联合求解有 214 个时刻的全队位置误差更小，另 66 个更大。间距分别为 219 和 61 个时刻。

### 从源码复现

在仓库根目录运行。下面使用 Windows PowerShell 和 Python 3.10，需先按[原生工具](../README.md#原生工具)配置 MoonBit 和 C 编译器。使用当前 main 的 `bench`，输出目录 `out/miluv-uwb` 须不存在。

~~~powershell
. ./scripts/env.ps1
moon update
moon build --target native --release
python -m pip install -r validation/requirements.txt requests
python validation/test_miluv_sensors.py
python validation/miluv_localization.py _build/native/release/build/bench/bench.exe _build/native/release/build/cmd/cmd.exe out/miluv-cache out/miluv-uwb --expect docs/miluv-localization.json
~~~

[下载器](../validation/miluv_fetch.py)通过 HTTP Range 按需获取 ZIP 中的 9 个 CSV，核对 CRC 和固定的 SHA-256。可预先在 `out/miluv-cache/default_3_random_0/ifo00N/` 分别放入 `uwb_range.csv`、`height.csv`、`mocap.csv`，缓存命中时会核对哈希并离线复用。输出包括两份估计、参考 CSV、配置、逐帧报告、`compare/studio.html` 和 `validation.json`。

在 [MoonEvo Studio](https://mrzhao2018.github.io/MoonEvo/) 选择 **实验项目 → 打开项目文件**，载入输出目录的 `miluv.moonevo.json`。勾选两组点 **对比所选** 查看三机位置误差。点各自的 **复算** 可看机对间距和轨迹。Studio 复算导出的轨迹指标，定位求解由原生基准完成。可以先看两个时刻（括号内为距首帧的时间）。

- **40.0 秒（+24.0 秒）**，ifo002 位置误差从 81.49 cm 降到 19.06 cm。
- **37.0 秒（+21.0 秒）**，ifo001 位置误差从 13.84 cm 增至 23.53 cm。

### 估计器能看到什么

1. [传感器提取脚本](../validation/miluv_sensors.py)只取主动测距的 `timestamp,from_id,to_id,range` 和测高的 `timestamp,range`。秒按十进制就近取整至纳秒。使用已校准的 `range`，排除 `gt_range`、偏差、动捕位置和四元数列。按发起端去重，保留 1,488 条锚点和 987 条机间测距，排除 987 条接收端副本。
2. 采用 [MILUV 开发套件的标定](https://github.com/decargroup/miluv/tree/399ad46f4e6e88c3c98b40aae33fe8e2c6719cff/config)（[MIT 许可](../third_party/miluv/LICENSE)）。实验对应锚点布局 0，六个锚点位于 Vicon 世界系，每架机有两个机体系天线偏移。高度取测高读数减去各机固定偏差，按测距时刻和输出时刻线性插值。拒绝外推或跨越超过 100 ms 的测高缺口。
3. [MoonBit 定位器](../bench/uwb.mbt)只读 `observations.json`。在 [16, 44) 秒以 10 Hz 输出机体中心位置。每个时刻 t 独立使用 [t − 0.5, t + 0.5) 秒的观测。窗口内水平匀速、偏航恒定，横滚和俯仰近似为零。天线位置由中心位置、速度、测量时间和按偏航旋转的天线偏移计算。两组共用实测高度。
4. 以锚点距离平方差估计水平初值，速度从零开始，偏航从四个相隔 90° 的初值分别优化。逐机取代价最小的解，再以它为起点加入机间约束。两组都用 10 cm 尺度的伪 Huber 损失和阻尼高斯–牛顿迭代，每次拟合最多 80 步。只导出位置，速度和偏航用于拟合。
5. [评分脚本](../validation/miluv_localization.py)在两份估计写完且覆盖全部时刻后才加载动捕，按相同时刻线性插值，最大允许跨度 50 ms。禁用配准和时间偏移，缺帧即失败。[NumPy 复核](../validation/miluv_score.py)逐帧检查位置、有符号及绝对间距误差，复核统计量和共同时间轴，绝对和相对容差均为 1e−9。`--expect` 另检查传感器计数、覆盖和 14 项 RMSE，跨构建容差为 1e−5 m。

### 独立求解与适用范围

可选运行 `python validation/miluv_scipy.py out/miluv-uwb`，用 SciPy 数值差分重新拟合全部窗口。它只根据观测初始化，求解后再与 MoonBit 输出比较。使用 SciPy 1.15.3 时，联合解 840 个水平位置的最大差为 1.14 微米。逐机解中 838 个相差不到 0.1 mm，ifo002 在 40.1、40.2 秒分别相差约 1.47、1.92 m。两种优化器在这两个窗口找到了不同的局部解。以上是**求解器之间的差异**。评分保留 MoonBit 全部输出，未根据真值选解或删帧。

本实验使用[上游预处理](https://github.com/decargroup/miluv/blob/399ad46f4e6e88c3c98b40aae33fe8e2c6719cff/preprocess/process_uwb.py)后的观测和标定，不能排除上游校准或筛选对动捕信息的依赖。结果仅描述这段 28 秒飞行的离线定位。窗口相互重叠并使用未来观测，不能外推到实时精度、控制性能或其他飞行，也不用于复现或排名[官方 EKF](https://www.decar.ca/miluv/docs/examples/ekf/)。

## 仅动捕的留出重建

以下实验仅提取三机的 `mocap.csv`，位置用米，四元数 xyzw。使用动捕刚体坐标系，不推断相机或机体外参。

从仓库根目录在安装 validation/requirements.txt 的 Python 环境运行，首次联网下载还需 requests。输出目录须不存在。

~~~powershell
./scripts/check.ps1 -Out out/build-miluv
python -m pip install requests
python validation/miluv.py _build/native/release/build/cmd/moonevo.exe out/miluv-cache out/miluv-run
~~~

下载器通过 HTTP Range 读取 ZIP 目录和指定成员，核对 CRC 和各 CSV 的 SHA-256。也可将手动下载的三个文件放到 out/miluv-cache/default_3_random_0/ifo00N/mocap.csv 后离线运行。脚本写出转换数据、配置、MoonBit 报告、validation.json 及 compare/studio.html。

### 方法与边界

取 [15,45) 秒三机轨迹，各自保留每第 10 或 20 个样本，两组都从首个样本开始。以 ifo001 的 [16,44) 秒为轴，排除与任一保留样本重合的时刻。其余两台机器人的参考值从完整动捕序列插值。MoonEvo 禁用配准，位置线性插值、姿态 SLERP，端点最大跨度 300 ms。独立使用 NumPy 和 SciPy 复算每机位置、三对相对位置及角度，逐帧检查时间戳和数值，绝对与相对容差均为 1e-8。

| 降采样步长 | 共同评估时刻 | 全队位置 RMSE | ifo001 → ifo002 相对位置 RMSE | 同一机对旋转 RMSE |
|---|---:|---:|---:|---:|
| 10 | 2517 | 2.030 mm | 23.722 mm | 0.771° |
| 20 | 2517 | 3.078 mm | 34.310 mm | 1.124° |

全队按 7551 个位置样本等权。两组使用同一段飞行，仅衡量降采样后重建轨迹的偏差，不能解释为独立定位算法的精度、控制误差或四领机编队验证。

## v0.8 异步采样与丢帧实验

复用上面的动捕缓存。参考序列与估计序列都由同一段动捕数据生成，验证的是能否恢复人为注入的时间差。以下命令在仓库根目录运行。

~~~powershell
python validation/async_miluv.py _build/native/release/build/cmd/moonevo.exe out/miluv-cache out/miluv-async
~~~

三台机器人分别在 [16, 44) 秒以 50 ms 名义周期取样。参考时刻按 0、2、2、0、0 ms 循环抖动。估计时刻再增加 6、7、8、9、8 ms 的循环偏移。对每个估计时刻 t，从原始轨迹的 t − d 处插值得到位置和姿态，d 为注入时移。去掉估计序列的第 470 至 479 帧（从零起算），以 12 ms 容差关联。

每机在 560 帧中保留 550 对有效观测。时移估计仅使用第 0 至 469 帧，缺口后的数据仍参与逐帧评估。结果文件 validation.json 包含每台机器人的各轴输出，包括空值。

| 注入 d | 有估计的轴数 | 有效输出 | 未给出估计 |
|---:|---:|---:|---|
| −200 ms | 8 / 9 | 均为 −200 ms | ifo001 Z |
| 0 ms | 8 / 9 | 均为 0 ms | ifo001 Z |
| +350 ms | 8 / 9 | 均为 +350 ms | ifo001 Z |

回归要求每组至少八轴有结果，每个已报告结果误差不超过一个采样周期。三种时移均为 50 ms 的整数倍，不能据此声称亚帧精度。该实验无法区分控制响应和时钟误差，也没有测量 MILUV 设备本身的延迟。
