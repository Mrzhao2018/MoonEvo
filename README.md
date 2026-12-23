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

## MoonEvo Studio · 双机回放预览

运行 `demo pair` 后，双击输出目录中的 **studio.html**。这个独立页面内含合成样本和 MoonBit 计算结果，无需服务器。点击间距曲线可跳转，拖动时间轴或逐帧查看输入行。切换逐机对齐与共享对齐，检查为什么位置误差变了，原始间距却保持不变。拖动旋转三维轨迹，滚轮缩放，或切换到等比例 XY 俯视图。

## 十机实验

![合成编队中 9 号偏离目标，随后编队压平并短时缺测](docs/tetra.svg)

四架领机确定三维仿射变换，另外六架用于独立检查。5–7 秒，9 号机高出目标 12 cm。12–16 秒，编队被压成平面，跟随机仍然能准确落在边上。此时体积比降至零，解释了为什么还要同时看队形的秩和体积。17–18 秒缺少一架领机，仍可计算的机对保留结果。

## 从数据到报告

- CSV 与 TUM 输入，纳秒时间关联，平移 APE、固定位姿步长 RPE、机间距离、仿射留出与退化诊断。
- `summary.json` 提供统计量和覆盖率，`samples.csv` 追溯输入行，`alignment.json` 记录变换，`overview.svg` 可离线打开。
- [库调用示例](api_test.mbt) · [公共接口](pkg.generated.mbti) · [输入与计算约定](docs/methods.md) · [NumPy 和 evo 对照](docs/validation.md)

## English quick start

MoonEvo compares individual and shared rigid fits, inter-robot spacing and affine formation quality. Run `moon update` followed by `./scripts/check.ps1` in PowerShell with MoonBit and x64 MSVC installed. The script builds the CLI, runs native tests and checks two synthetic experiments. Open the output SVGs offline. The pair demo also writes a self-contained studio.html with a timeline, frame stepping and three alignment views.

Use the commands above with a fresh output directory. Edit [pair.json](examples/pair.json) to evaluate other trajectories. CSV timestamps are integer nanoseconds. TUM timestamps are decimal seconds and quaternions use xyzw. Python is optional for independent numerical checks.

## 项目与许可

项目源于作者的多机编队实验。公开示例全部由 MoonBit 生成。实验原始日志、恢复脚本和实飞图表不随仓库分发。当前版本为本地开发成果的首次公开基线。

[Apache-2.0](LICENSE) · [参与开发与 AI 辅助说明](CONTRIBUTING.md) · [后续工作](ROADMAP.md)
