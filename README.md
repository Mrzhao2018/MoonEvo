# MoonEvo

[![Native + WasmGC](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml/badge.svg)](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) [![License](https://img.shields.io/badge/license-Apache--2.0-18665c)](LICENSE)

**用 MoonBit 评估机器人轨迹和多机协同。** 同一套算法可以在浏览器本地、命令行和其他 MoonBit 项目中运行。

[浏览器快速开始](#浏览器快速开始) · [原生工具](#原生工具) · [算法与数据格式](docs/methods.md) · [MILUV 实验](docs/miluv.md) · [路线图](ROADMAP.md) · [English](#english-quick-start)

![MoonEvo Studio 等距转向实验，6 秒时机间位置误差为 1.4142 米](docs/studio-browser.png)

## 浏览器快速开始

1. 在 [GitHub Actions](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) 打开最近一次成功的 v0.5 构建，下载 **Artifacts → MoonEvo-Studio**。解压后用支持 WasmGC 的浏览器打开 `MoonEvo-Studio.html`。也可以按下方命令从源码生成。
2. 点击 **等距转向**，把误差序列切换到 **机间位置 · A → B**，点击 **定位峰值**。第 6 秒，B 从 A 正前方转到左侧。两机仍相距 1 m，但在 A 的坐标系中，B 的位置偏差达到 √2 m。
3. 自己分析时，分别拖入参考和估计轨迹，选择格式，点击 **开始分析**。在曲线或时间轴上定位原始行，下载 `summary.json` 和 `samples.csv`。

工作台将 MoonBit 编译的 WasmGC 模块嵌入一个 HTML 文件，在 Web Worker 内计算。无需本地服务器，页面不上传轨迹。清空或重新选择文件会移除上次结果，导出的报告仍保留原始行号和数据来源。

### 输入自己的轨迹

| 格式 | 时间与字段 |
|---|---|
| 多机 CSV | 首行 `t_ns,robot_id,x,y,z`，可追加 `,qx,qy,qz,qw`。时间为十进制整数纳秒 |
| 单机 TUM | 每行 `time x y z qx qy qz qw`，空格分隔，十进制秒，最多 9 位小数 |

可先用仓库里的 [reference.csv](examples/reference.csv) 和 [estimate.csv](examples/estimate.csv)。位置单位为米，各机时间严格递增，两侧 ID 集合一致。直接比较原始位置时须统一世界系和时钟。

- 默认按 ID 字符串升序取第一台的参考时间轴，精确匹配。**时间关联与配置**中可设置估计时间偏移和近邻容差（纳秒），容差同时限制参与计算的时间跨度。填写正的插值上限会改用有界线性插值与姿态 SLERP，不外推。
- [配置 JSON](examples/pair.json) 可指定锚机、机对、配准模式、编队模板及评估窗口。导入配置后由其指定格式、偏移和容差，文件内容仍来自手动选择。无配置时来源列默认使用 `reference.csv` 和 `estimate.csv` 这两个逻辑名称。
- 工作台每侧接收一个 UTF-8 文件，每文件最多 16 MiB，最多 64 台机器人。锚机帧数 × (8 × 机器人数量 + 4 × 机对数量 + 20) 不超过 500,000。数据过大时请缩短输入片段、指定机对或使用 CLI。
- 空间图显示参考与原始估计位置。配准后的统计、机间误差和缺测情况见曲线与表格。多文件批处理、偏移扫描、多实验对比以及专用回放使用原生 CLI。

### 从源码生成工作台

在仓库根目录使用 MoonBit 和 Node.js（本地验证使用 Node.js 22）。

```sh
moon update
moon build browser --target wasm-gc --release
node browser/build.cjs
```

生成的 `out/MoonEvo-Studio.html` 可以单独复制。源码模板 `browser/index.html` 需先通过构建脚本嵌入计算模块。

## 原生工具

Windows x64 需要 [MoonBit](https://www.moonbitlang.com/download/) 和带 C++ 桌面开发组件的 Visual Studio。以下示例使用 PowerShell 7，输出目录应为空或不存在。

```powershell
moon update
./scripts/check.ps1 -Out out/check
$exe = './_build/native/release/build/cmd/moonevo.exe'
& $exe demo pair --out out/pair
& $exe demo direction --out out/direction
& $exe demo tetra --out out/tetra
& $exe eval --config examples/pair.json --out out/custom
```

`demo` 生成可直接打开的专用 `studio.html` 回放。自定义 `eval` 输出统计、逐帧数据、配准变换和 SVG 概览。配置中路径相对于 JSON 文件。退出码 0 表示成功，2 表示命令、配置或输出目录无效，1 表示读取、计算或写入失败。

### 三个可复现实验

| 示例 | 观察要点 |
|---|---|
| 双机间距 `pair` | 逐机配准 RMSE 接近 0，共享配准为 0.10 m，原始间距偏差为 0.20 m |
| 等距转向 `direction` | B 同时转动机头，6 秒后 A → B 和 B → A 的相对位置误差分别为 1.414 m 和 0 m |
| 十机编队 `tetra` | 5–7 秒 9 号机偏移 12 cm，12–16 秒队形降维，17–18 秒领机缺测 |

![十机编队的合成验证](docs/tetra.svg)

专用回放支持空间旋转、逐帧定位和机间矩阵。仅含位置的十机示例比较世界系向量，不推断机体姿态。间距阈值只检查采样时刻。实飞复盘的矩阵使用各机目标，报告中的编队间距则从领机计划推算。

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

### 时间偏移敏感性实验

在仓库根目录运行以下命令，使用新的空输出目录。

~~~powershell
$exe = './_build/native/release/build/cmd/moonevo.exe'
& $exe scan --config examples/pair.json --out out/scan --offsets-ns "-50000000,0,50000000" --interpolate-ns 100000000
~~~

打开 out/scan/scan.html 切换机器人。每个候选值（纳秒）叠加到已配置的估计时间戳上。每台机器人独立使用自己的参考时间轴和 eval_ns 窗口，比较同一世界系中的原始位置，不做空间配准。scan.json 记录各候选覆盖率、各自 RMSE 和所有候选共同有效帧上的 RMSE，无交集时共同指标为空。覆盖变化、运动规律和跟踪延迟都会影响结果，不能据此自动校准时钟。省略 --interpolate-ns 则使用配置的近邻匹配。

## 作为 MoonBit 库使用

核心包 `mrzhao2018/moonevo` 不依赖文件系统。可直接传入内存轨迹，通过 `evaluate` 获取统计和配准结果，用逐行回调处理明细，或通过 `on_pose` 读取关联后的参考与估计位置。参见[公共 API 示例](api_test.mbt)、[接口清单](pkg.generated.mbti)和[计算约定](docs/methods.md)。

## 验证

```powershell
# 先运行上面的原生检查和工作台构建
moon test . --target wasm-gc
node validation/wasm.cjs out/check
```

- 原生与 WasmGC 在三组合成实验和一组 CSV 配置上对照 110,838 行结果。时间戳、有效性、来源和缺测原因逐行比对，数值容差为绝对 1e-8 加相对 1e-8。
- [MILUV 三机动捕留出实验](docs/miluv.md)比较两种降采样步长的重建误差，使用 2,517 个相同的评估时刻。它不衡量独立定位算法的精度。
- [原生基线与独立数值验证](docs/validation.md)包含 NumPy、SciPy、evo 的复现命令及性能记录。

## English quick start

MoonEvo evaluates individual trajectories, relative poses and formation geometry in MoonBit. Run `moon update`, `moon build browser --target wasm-gc --release` and `node browser/build.cjs`. Open `out/MoonEvo-Studio.html` in a WasmGC-capable browser. Choose a built-in experiment or drop one UTF-8 file per side. CSV uses integer nanoseconds and TUM uses decimal seconds. Positions are in metres and quaternion order is xyzw. Computation stays on the device.

For native batch evaluation on Windows x64 with MSVC, run `./scripts/check.ps1 -Out out/check` in PowerShell. See the [sample configuration](examples/pair.json) and [library example](api_test.mbt).

## 项目与许可

项目源于作者的多机编队实验。内置示例由 MoonBit 生成。私人实飞日志和恢复脚本不随仓库分发。MILUV 数据遵循其[原始许可](docs/miluv.md)。

[Apache-2.0](LICENSE) · [参与开发与 AI 辅助说明](CONTRIBUTING.md) · [后续工作](ROADMAP.md)
