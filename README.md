# MoonEvo

[![Native + WasmGC](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml/badge.svg)](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) [![Public trajectories](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/public.yml/badge.svg)](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/public.yml) [![License](https://img.shields.io/badge/license-Apache--2.0-18665c)](LICENSE) · [English](#english-quick-start)

**MoonEvo 是用 MoonBit 编写的机器人轨迹评估工具。** 导入参考轨迹和估计轨迹，就能定位漂移开始的路段、比较多种算法，或检查多台机器人能否保持队形。

**[打开在线 Studio](https://mrzhao2018.github.io/MoonEvo/)** · **[回放三机实飞](https://mrzhao2018.github.io/MoonEvo/#miluv)** · [下载 v1.1.0](https://github.com/Mrzhao2018/MoonEvo/releases/tag/v1.1.0) · [命令行](#原生工具) · [Mooncakes 核心库](#作为-moonbit-库使用)

## 浏览器快速开始

用支持 WasmGC 的浏览器打开 [Studio](https://mrzhao2018.github.io/MoonEvo/)，选择分析任务，拖入文件。没有数据时，点 **浏览案例** 或 **下载模板**。轨迹只在本地处理，也可使用[单文件离线版](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/MoonEvo-Studio.html)。

| 我想知道 | 选择 | 用示例试一次 |
|---|---|---|
| 哪段轨迹偏差最大？ | 轨迹评估 | 用 [truth.tum](examples/tracks/truth.tum) 作参考，[full.tum](examples/tracks/full.tum) 作估计，点误差峰值回看原始帧。 |
| 哪个算法更准？ | 算法对比 | 用 [truth.tum](examples/tracks/truth.tum) 作参考，同时选择 [full.tum](examples/tracks/full.tum) 和 [partial.tum](examples/tracks/partial.tum)，查看覆盖率和共同帧误差。 |
| 两机间距偏了多少？ | 编队分析 | 导入 [reference.csv](examples/reference.csv) 和 [estimate.csv](examples/estimate.csv)，查看机间矩阵。双机间距 RMSE 为 **0.20 m**。 |

使用自己的多机数据时，每侧一个 CSV，首行用 `t_ns,robot_id,x,y,z`。时间为整数纳秒，每台机器人按时间严格递增，位置单位为米。先点 **检查数据** 核对时间和成员，再点 **开始分析**。

[输入格式与时间关联](docs/studio-guide.md#输入自己的轨迹) · [标注和片段对比](docs/studio-guide.md#标注和片段对比) · [保存实验项目](docs/studio-guide.md#保存和复算实验项目) · [Studio 完整指南](docs/studio-guide.md)

在线 Studio 和原生 CLI 共用 MoonBit 评估核心。浏览器用 [WasmGC](browser/bridge.mbt) 在后台计算轨迹误差、算法排名和最近机对，用 [MoonBit 的 JS 后端](browser/model) 处理导入校验、纳秒级时间偏移和片段对比。[从源码构建](docs/studio-guide.md#从源码生成工作台)

## 三机实飞中，加入机间测距能改善多少？

[在线 Studio v1.2 预览](https://mrzhao2018.github.io/MoonEvo/#miluv) 可切换 15 场 MILUV 实飞。先看 [29 秒的间距改善](https://mrzhao2018.github.io/MoonEvo/#miluv?time=29.0&id=2&metric=separation)，1 号机和 3 号机的间距误差从 **44.62 cm 降至 5.45 cm**。拖动三维图旋转，点选飞机，沿时间轴检查测距窗口。

[![MILUV 三机实飞回放。白色为动捕真值，橙色为独立定位，青色为协同定位](docs/studio-miluv.png)](https://mrzhao2018.github.io/MoonEvo/#miluv?time=29.0&id=2&metric=separation)

两组都使用固定锚点测距与测高，协同组额外加入机间测距。定位在离线滑窗中完成，浏览器用 MoonBit 复算误差。

| 评估范围 | 全队位置 RMSE 降幅 | 机间距 RMSE 降幅 |
|---|---:|---:|
| [在线演示的 28 秒](docs/miluv.md) | 21.73% | 50.29% |
| [11 次可评分飞行的降幅中位数](docs/miluv-suite.md) | **30.77%** | **58.79%** |

共检查 15 次双标签实飞。排除测高异常等无效窗口后，11 次可评分飞行的两项误差均下降。另 4 次测距太稀，1 秒窗口无法同时定位三机。

**全队更准，单机也会更准吗？** [第 185 秒](https://mrzhao2018.github.io/MoonEvo/#miluv/noAprilTags_3_random3_2b?time=185.0&id=3)的 3 号机只有单侧测距，协同误差增加了 5.35 米。[第 57 秒](https://mrzhao2018.github.io/MoonEvo/#miluv/noAprilTags_3_random3_2b?time=57.0&id=2)的 2 号机没触发预警，误差仍增加了 61 厘米。[查看诊断方法和局限](docs/miluv-reliability.md)

## 原生工具

**Windows x64**　解压[便携包](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/MoonEvo-1.1.0-Windows-x64.zip)，在 `moonevo.exe` 所在目录打开 PowerShell。

~~~powershell
.\moonevo.exe eval --config examples/pair.json --out run
~~~

**Linux 和 macOS**　安装 [MoonBit](https://www.moonbitlang.com/download/) 和 C 编译器，在仓库根目录运行。

~~~sh
moon update
moon run cmd --target native --release -- eval --config examples/pair.json --out run
~~~

打开 `run/report.md`，核对双机间距 RMSE 为 **0.20 m**。换成自己的轨迹时，修改[配置文件](examples/pair.json)中相对该文件的路径，每次使用新的输出目录。

[从源码构建与更多命令](docs/native-guide.md) · [Windows 便携包与校验值](docs/portable.md) · [指标和报告字段](docs/methods.md)

## 作为 MoonBit 库使用

在已有 MoonBit 项目中运行 `moon add Mrzhao2018/moonevo@0.1.1`，在 `moon.pkg` 中导入 `"Mrzhao2018/moonevo" @e`。用 `@e.evaluate_text(ref, est)` 直接评估两份 CSV 文本。核心库 0.1.1 与 CLI 和 Studio 1.1.0 使用相同的评估引擎。

[Mooncakes](https://mooncakes.io/docs/Mrzhao2018/moonevo) · [从空项目运行双机示例](README.mbt.md) · [API 与批量导出](docs/developers.md)

## 验证

**百万帧预配对轨迹用时 4.02 秒。** 同一台 Windows 电脑上，MoonEvo Native 的处理速度为 evo 1.38.0 Python API 的 **19.29 倍**，峰值工作集低 **62.8%**。三轮取中位数，包含启动、读取合成 TUM 文件和三项平移指标。常规 CLI 加上时间关联、诊断和报告，关闭逐样本导出后用时 9.07 秒。

另用 7 组公开轨迹逐项对照 evo 的 155,050 个误差值，最大平移差为 9.36 × 10⁻¹³ m，最大旋转差为 8.53 × 10⁻¹⁴ °。

[对照实验与复现命令](docs/benchmark.md) · [原始计时](docs/suite-runs.csv) · [跨平台测试](docs/compatibility.md) · [独立数值验证](docs/validation.md)

## English quick start

[Open Studio](https://mrzhao2018.github.io/MoonEvo/) to evaluate robot trajectories locally, or [replay a three-drone flight](https://mrzhao2018.github.io/MoonEvo/#miluv) to compare independent and cooperative localization. [CLI and build instructions](docs/native-guide.md#english-quick-start) · [MoonBit library example](README.mbt.md)

## 项目与许可

MoonEvo 源于作者的多无人机编队控制实验，代码采用 [Apache-2.0](LICENSE)。在线版包含 Shalaby 等人的 [MILUV v1](https://doi.org/10.25452/figshare.plus.28386041.v1) 派生轨迹，沿用 [CC BY 4.0](examples/miluv/README.md)。私人实飞日志不随仓库分发。

[Studio 第三方许可与声明](https://mrzhao2018.github.io/MoonEvo/#licenses) · [moonbitlang/core 许可](third_party/moonbitlang-core/LICENSE) · [NOTICE](third_party/moonbitlang-core/NOTICE)

[发布说明](docs/1.1.0.md) · [路线图](ROADMAP.md) · [参与开发与 AI 辅助说明](CONTRIBUTING.md)
