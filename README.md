# MoonEvo

[![Native checks](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml/badge.svg)](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) [![License](https://img.shields.io/badge/license-Apache--2.0-18665c)](LICENSE)

**Multi-robot trajectory evaluation and formation analysis in MoonBit**

多机器人轨迹评估与编队分析 · [快速开始](#快速开始) · [English](#english-quick-start) · [算法](docs/methods.md) · [验证](docs/validation.md) · [路线图](ROADMAP.md)

两架飞机各自的轨迹都能完美对齐，为什么它们之间的距离始终差了 20 厘米？

![双机合成实验，独立配准消除了各机的位置偏差，共享配准保留了偏差](docs/pair.svg)

| 同一组 201 帧合成轨迹 | RMSE | 解读 |
|---|---:|---|
| 逐机 SE(3) 对齐 | ≈ 0 m | 各机的恒定偏移被单独消除 |
| 全队共享 SE(3) 对齐 | 0.10 m | 两架飞机向相反方向各偏移 10 cm |
| 原始机间距离 | 0.20 m | 参考间距 1.0 m，实际间距 1.2 m |

## 快速开始

已验证 Windows x64。安装 [MoonBit](https://www.moonbitlang.com/download/) 和 Visual Studio 的“使用 C++ 的桌面开发”组件，在项目根目录用 PowerShell 运行

```powershell
moon update
./scripts/check.ps1
```

脚本加载 x64 MSVC，检查、测试、构建原生可执行文件，运行两组合成实验并复算示例配置。打开输出目录下的 `pair/overview.svg` 和 `tetra/overview.svg`。首次安装依赖可联网，运行示例无需 Python、ROS 或无人机。

```powershell
$exe = './_build/native/release/build/cmd/moonevo.exe'
& $exe demo pair --out out/pair
& $exe demo tetra --out out/tetra
& $exe eval --config examples/pair.json --out out/custom
```

使用空目录或新目录。复制 [配置范本](examples/pair.json)，把路径改成相对于配置文件的路径。退出码 0 表示成功，2 表示命令、配置或输出目录无效，1 表示读取、计算或写入失败。

## v0.3 · 机间关系

运行 `& $exe demo direction --out out/direction`，打开输出的 **studio.html**。在 6 秒处，B 相对 A 从正前方转到左侧，两机仍相距 1 m。选 A → B 可见相对位置误差 141.42 cm、旋转误差 90°。B 的机头也跟着转动，因此反向观察 B → A 的位置误差为零。点击矩阵单元、切换指标或拖动向量图，时间轴与轨迹复盘共用当前帧。

双机、十机演示和专用实飞回放都提供机间视图。只有位置的十机输入使用世界系向量，不推断机体姿态。实飞矩阵比较各机跟踪目标，和报告里按领机计划推算的编队间距分开解读。自定义 eval 仍通过 summary.json 与 samples.csv 查看指标。插值、姿态和时间规则见[计算约定](docs/methods.md)。

## MoonEvo Studio · 离线三维回放

运行 `demo pair` 后，双击输出目录中的 **studio.html**。这个独立页面内含合成样本和 MoonBit 计算结果，无需服务器。点击间距曲线可跳转，拖动时间轴或逐帧查看输入行。切换逐机对齐与共享对齐，检查为什么位置误差变了，原始间距却保持不变。拖动旋转三维轨迹，滚轮缩放，或切换到等比例 XY 俯视图。

运行 `demo tetra` 后打开 `out/tetra/studio.html`。合成示例默认定位到 5.00 s，此时 9 号机的留出残差达到 12 cm。顶部卡片显示当帧指标与全程范围。点选机号可联动误差图，空格播放或暂停，左右方向键逐帧查看（页面主体获得焦点时）。时间轴的粉色区段表示有飞机缺测。选择“最低体积比”对照实线和虚线，观察领机由四面体降为平面。十机视图跟随参考队形中心自动取景，距离以数值为准。

“间距提醒”接受以米为单位的正数，只统计同一快照中有测量值的机对。点击“下一次低于阈值”可逐帧定位。阈值由使用者设定，采样间隔内的最小距离未知。该功能仅用于离线复盘。

### 多实验对比

v0.4 新增机间位置与旋转对比。选择每条序列等权或每个样本等权，查看整体 RMSE 的计算分母。点击共同帧列的段数、各实验无效帧数可查看时间范围和排除原因。位置与旋转分别显示厘米和度，未提供姿态时对应按钮禁用。


```powershell
# 用参考轨迹本身作为理想对照，保留模板和时间轴
$cfg = Get-Content out/tetra/config.json -Raw | ConvertFrom-Json
$cfg.estimate[0].path = "reference.csv"
$cfg | ConvertTo-Json -Depth 12 | Set-Content out/tetra/ideal.json -Encoding utf8NoBOM
& $exe eval --config out/tetra/ideal.json --out out/ideal
& $exe compare --out out/compare out/tetra out/ideal
```

在 PowerShell 7 中运行上述命令。打开 `out/compare/studio.html`，可追加更多结果目录。首个目录作为基准，箭头表示相对基准的误差变化，同一指标共用刻度。每条序列取各实验纳秒时间戳交集，无共同帧时结果为空。共同时间戳与原始单位（米或度）的数值保存在 `comparison.json`。

仅比较同一任务及时间原点的实验。程序核对来源标签、坐标系、时钟、锚机、时间容差、模板及机器人集合，但不能自动证明任务相同。不同元数据布局可能被拒绝。比较不重新配准，不做时钟漂移校正。

## 十机实验

![合成编队中 9 号偏离目标，随后编队压平并短时缺测](docs/tetra.svg)

四架领机确定三维仿射变换，另外六架用于独立检查。5–7 秒，9 号机高出目标 12 cm。12–16 秒，编队被压成平面，跟随机仍然能准确落在边上。此时体积比降至零，解释了为什么还要同时看队形的秩和体积。17–18 秒缺少一架领机，仍可计算的机对保留结果。

## 从数据到报告

- CSV 与 TUM 输入，纳秒时间关联，平移 APE、固定位姿步长 RPE、机间距离、仿射留出与退化诊断。
- `summary.json` 提供统计量和覆盖率，`samples.csv` 追溯输入行，`alignment.json` 记录变换，`overview.svg` 可离线打开。
- [库调用示例](api_test.mbt) · [公共接口](pkg.generated.mbti) · [输入与计算约定](docs/methods.md) · [NumPy 和 evo 对照](docs/validation.md)

## English quick start

MoonEvo compares individual and shared rigid fits, inter-robot spacing and affine formation quality. Run `moon update` followed by `./scripts/check.ps1` in PowerShell with MoonBit and x64 MSVC installed. The script builds the CLI, runs native tests and checks two synthetic experiments. Open the output SVGs offline. Both demos produce a standalone 3D studio.html. Use the pair replay to switch alignment modes or the tetra replay to inspect peaks, formation rank and closest pairs. Run `compare --out out/compare RUN1 RUN2` to compare raw tracking and holdout RMSE on common timestamps.

Use the commands above with a fresh output directory. Edit [pair.json](examples/pair.json) to evaluate other trajectories. CSV timestamps are integer nanoseconds. TUM timestamps are decimal seconds and quaternions use xyzw. Python is optional for independent numerical checks.

## 项目与许可

项目源于作者的多机编队实验。公开示例全部由 MoonBit 生成。实验原始日志、恢复脚本和实飞图表不随仓库分发。

[Apache-2.0](LICENSE) · [参与开发与 AI 辅助说明](CONTRIBUTING.md) · [后续工作](ROADMAP.md)

### 时间偏移敏感性实验

在仓库根目录运行以下命令，使用新的空输出目录。

~~~powershell
$exe = './_build/native/release/build/cmd/moonevo.exe'
& $exe scan --config examples/pair.json --out out/scan --offsets-ns "-50000000,0,50000000" --interpolate-ns 100000000
~~~

打开 out/scan/scan.html 切换机器人。每个候选值（纳秒）叠加到已配置的估计时间戳上。每台机器人独立使用自己的参考时间轴和 eval_ns 窗口，比较同一世界系中的原始位置，不做空间配准。scan.json 记录各候选覆盖率、各自 RMSE 和所有候选共同有效帧上的 RMSE，无交集时共同指标为空。覆盖变化、运动规律和跟踪延迟都会影响结果，不能据此自动校准时钟。省略 --interpolate-ns 则使用配置的近邻匹配。

[复现 MILUV 三机动捕降采样实验](docs/miluv.md) · 含时间窗口、数据校验、独立 SciPy 对照和限制说明。
