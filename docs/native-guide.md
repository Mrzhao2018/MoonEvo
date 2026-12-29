# MoonEvo 命令行与核心库

[返回首页](../README.md) · [Studio 使用指南](studio-guide.md) · [下载 v1.1.0](https://github.com/Mrzhao2018/MoonEvo/releases/tag/v1.1.0) · [输入、算法和报告](methods.md)

| 任务 | 命令或入口 |
|---|---|
| 运行合成实验 | [四个示例](#四个可复现实验) · `demo` |
| 评估一组轨迹 | [原生工具](#原生工具) · `eval` |
| 在同一份真值上比较算法 | [多算法对比](#一份真值对比多种算法) · `compare-tracks` |
| 比较多个实验的报告目录 | [多实验对比](#多实验对比) · `compare` |
| 检查采样时差 | [时间偏移敏感性实验](#时间偏移敏感性实验) · `scan` |
| 在程序中调用 | [MoonBit 核心库](#作为-moonbit-库使用) |
| 复核精度和性能 | [验证](#验证) · [百万帧耗时](#百万帧配对评估) |

## 原生工具

### 直接使用 Windows 便携包

[下载 Windows x64 压缩包](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/MoonEvo-1.1.0-Windows-x64.zip)并完整解压。在 `moonevo.exe` 所在目录打开 PowerShell，无需安装 MoonBit。

~~~powershell
.\moonevo.exe eval --config examples/pair.json --out run
~~~

打开 `run/report.md`，双机间距 RMSE 应为 0.20 m。[便携包使用说明](portable.md) · [SHA-256 校验值](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/SHA256SUMS.txt)

### 从源码运行

以下两节从项目根目录执行。还没下载源码时先运行

~~~sh
git clone https://github.com/Mrzhao2018/MoonEvo.git
cd MoonEvo
~~~

#### Linux 和 macOS

安装 [MoonBit](https://www.moonbitlang.com/download/) 和系统 C 编译器后，在仓库根目录运行以下命令。输出目录应为空或不存在。

```sh
moon update
moon run cmd --target native --release -- eval --config examples/pair.json --out out/pair
moon run cmd --target native --release -- compare-tracks --config examples/tracks/job.json --out out/tracks
```

打开 `out/pair/report.md`，双机间距 RMSE 应为 0.20 m。再看 `out/tracks/scores.csv` 中的 `ape_m`。Full 的全程 RMSE 约为 0.378 m，在两条轨迹的共同帧上接近 0 m。原因是 Partial 恰好缺少偏差最大的那一帧。[复现实验与跨平台检查](compatibility.md#跨平台检查)

#### Windows

Windows x64 需要 [MoonBit](https://www.moonbitlang.com/download/) 和带 C++ 桌面开发组件的 Visual Studio。以下示例使用 PowerShell 7，输出目录应为空或不存在。

```powershell
moon update
./scripts/check.ps1 -Out out/check
$exe = './_build/native/release/build/cmd/moonevo.exe'
& $exe demo pair --out out/pair
& $exe demo direction --out out/direction
& $exe demo tetra --out out/tetra
& $exe demo timing --out out/timing
& $exe eval --config examples/pair.json --out out/custom --threshold-m 0.10
```

双机示例与十机退化实验会生成专用 `studio.html` 回放。`demo timing` 输出 CSV、配置与报告，交互回放使用单文件 Studio。自定义 `eval` 输出统计、逐帧数据、配准变换和 SVG 概览。配置中路径相对于 JSON 文件。退出码 0 表示成功，2 表示命令、配置或输出目录无效，1 表示读取、计算或写入失败。

在评估、演示或实飞命令末尾追加 `--threshold-m` 和正数即可调整阈值。新增输出包括 `events.csv`、`report.md`、`metrics.tex`，对比命令另存 `comparison.md`。

### 批量评估与导出

十机各一万帧、45 个机对的完整导出测试中，峰值工作集从约 1.25 GiB 降至 149 MiB。只需要报告时可在 `eval` 命令末尾加 `--no-samples`，省去约 303 MB 明细。后续需要 `compare` 时请保留明细。

[MoonBit 接入与性能复现](developers.md) · [原始测量记录](benchmark-v09.csv)

## 四个可复现实验

| 示例 | 观察要点 |
|---|---|
| 异步变道 `timing` | 240 帧中有效配对 230 帧，前 180 帧为最长连续段，取两侧重叠时间得到 179 个网格点 |
| 双机间距 `pair` | 逐机配准 RMSE 接近 0，共享配准为 0.10 m，原始间距偏差为 0.20 m |
| 等距转向 `direction` | B 同时转动机头，6 秒后 A → B 和 B → A 的相对位置误差分别为 1.414 m 和 0 m |
| 十机编队 `tetra` | 5–7 秒 9 号机偏移 12 cm，12–16 秒队形降维，17–18 秒领机缺测 |

![十机编队的合成验证](tetra.svg)

专用回放支持空间旋转、逐帧定位和机间矩阵。仅含位置的十机示例比较世界系向量，不推断机体姿态。间距阈值只检查采样时刻。实飞复盘的矩阵使用各机目标，报告中的编队间距则从领机计划推算。

## 一份真值对比多种算法

在 Windows 便携包的根目录运行以下命令，或将可执行文件替换为本地构建的 CLI。

~~~powershell
.\moonevo.exe compare-tracks --config examples/tracks/job.json --out tracks
~~~

打开 `tracks/scores.csv`，先看 `ape_m` 的覆盖率、各自有效样本 RMSE 和共同样本 RMSE。[示例](../examples/tracks/job.json) 中 Full 跟踪了全部 7 帧，有一帧偏差 1 m。Partial 恰好漏掉这帧，且尺度放大了一倍。两者都用共同的 6 帧分别拟合 SE(3)。

| 算法 | 覆盖率 | 各自有效帧 RMSE | 共同帧 RMSE |
|---|---:|---:|---:|
| Full | 7/7 | 0.378 m | ≈ 0 m |
| Partial | 6/7 | 1.563 m | 1.563 m |

把配置里的 `alignment` 改为 `sim3`，换一个输出目录重跑。两者共同帧 RMSE 都接近零，但 Partial 的覆盖率仍然较低。直接比较全程 RMSE 会忽略漏帧的影响。

- 配置包含一份 `reference` 和至少两份 `estimates`，每份文件只含一条轨迹，`id` 须对应文件中的机器人，估计侧 `source` 用作唯一算法名。路径相对配置文件。支持 CSV、TUM、EuRoC，KITTI 需全部按行配对，名义 10 Hz。确认所有轨迹描述同一刚体、使用相同校正时钟，并已处理传感器外参。
- 默认顺序配对且不复用。可调整 `tolerance_ns`，或将其保持为零并追加 `--interpolate-ns MAX` 做有界插值。先在完整参考时间轴配对，再应用独立的 `fit_ns`、`eval_ns` 左闭右开纳秒窗口，空数组表示全程。配准选 `none`、`se3` 或 `sim3`。共同拟合点过少或共线时配准报错。
- `tracks.json` 保存变换、拟合时刻、评估时刻和逐帧值。每个指标独立计算交集，`common_indices` 是 `times_ns` 的零基索引。缺值为 null。RPE 以 `step` 个参考帧间隔为窗口，前 step 帧不计入分母，窗口不跨未匹配帧。缺少姿态时不计算旋转误差和机体系 RPE。`rpe_m` 保留原始尺度，Sim(3) 另给 `scaled_rpe_m`。
- MoonBit 可直接调用 [compare_tracks](../tracks.mbt)，先自行应用时间偏移。此功能保留逐帧数组，内存随算法数与参考帧数的乘积增长。原有 `compare` 仍用于比较已生成的多机实验目录。

## 多实验对比

先按 [Windows 源码示例](#windows) 生成十机实验，再与一个理想对照比较。选择每条序列等权或每个样本等权，查看整体 RMSE 的计算分母。点击共同帧列的段数、各实验无效帧数可查看时间范围和排除原因。位置与旋转分别显示厘米和度，未提供姿态时对应按钮禁用。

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

## 时间偏移敏感性实验

在仓库根目录运行以下命令，使用新的空输出目录。

~~~powershell
$exe = './_build/native/release/build/cmd/moonevo.exe'
& $exe scan --config examples/pair.json --out out/scan --offsets-ns "-50000000,0,50000000" --interpolate-ns 100000000
~~~

打开 out/scan/scan.html 切换机器人。每个候选值（纳秒）叠加到已配置的估计时间戳上。每台机器人独立使用自己的参考时间轴和 eval_ns 窗口，比较同一世界系中的原始位置，不做空间配准。scan.json 记录各候选覆盖率、各自 RMSE 和所有候选共同有效帧上的 RMSE，无交集时共同指标为空。覆盖变化、运动规律和跟踪延迟都会影响结果，不能据此自动校准时钟。省略 --interpolate-ns 则使用配置的近邻匹配。

## 作为 MoonBit 库使用

使用 `moonc 1.0.0-rc3` 验证。安装命令和导入路径区分大小写。

```sh
moon update
moon add Mrzhao2018/moonevo@0.1.1
```

在 `moon.pkg` 的导入列表中加入 `"Mrzhao2018/moonevo" @e`。[空项目完整示例](../README.mbt.md)自带 201 帧轨迹，无需下载数据集。运行后应看到引擎版本 `1.1.0` 和约 0.20 m 的间距 RMSE。

两份 CSV 文本可直接调用 `@e.evaluate_text(ref, est)`，TUM 文本另传 `tum_id="U"`。默认精确匹配，不做空间配准。参见[独立项目示例](developers.md)。

核心包 `Mrzhao2018/moonevo` 不依赖文件系统。可直接传入内存轨迹，通过 `evaluate` 获取统计和配准结果，用逐行回调处理明细，或通过 `on_pose` 读取关联后的参考与估计位置。参见[公共 API 示例](../api_test.mbt)、[接口清单](../pkg.generated.mbti)和[计算约定](methods.md)。

## 验证

[GitHub Actions 跨平台检查](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) · [公开数据回放](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/public.yml)

[MoonEvo × evo 全面对照报告](benchmark.md) · [离线交互页](benchmark.html)（下载 HTML 后打开）

7 组公开轨迹、12,989 对位姿，共核对 155,050 个平移和旋转误差值。最大绝对差分别为 9.36 × 10⁻¹³ m、8.53 × 10⁻¹⁴ °。详见[逐项数值](suite-accuracy.json)和[时间关联差异](suite-sync.json)。

<details>
<summary>历次性能优化与早期基线</summary>

- [向量布局、分块解码与指标统计](compact-benchmark.md) · [42 次原始记录](compact-runs.csv)
- [CSV 和 TUM 解析器优化](parser-benchmark.md) · [原始计时](parser-runs.csv)
- [优化前的 evo 对照](evo-benchmark.md) · [原始计时](evo-runs.csv)

</details>

在 Windows 上，从仓库根目录按 [Windows 源码示例](#windows) 生成 `out/check`，再按[工作台构建步骤](studio-guide.md#从源码生成工作台)生成 WasmGC 模块。最后运行

```powershell
moon test . --target wasm-gc
node validation/wasm.cjs out/check
```

- 原生与 WasmGC 在四组合成实验和一组 CSV 配置上对照 112,037 行结果。时间戳、有效性、来源和缺测原因逐行比对，数值容差为绝对 1e-8 加相对 1e-8。
- [MILUV 三机验证](miluv.md)逐帧核对传感器定位的三维位置与机对间距，提供[结果记录](miluv-localization.json)和独立 SciPy 求解脚本。另用 2,517 个留出时刻比较两种动捕降采样步长的重建误差。
- [原生基线与独立数值验证](validation.md)包含 NumPy、SciPy、evo 的复现命令及性能记录。

## 百万帧配对评估

在同一台 Windows 电脑上，MoonEvo Native 处理百万帧合成轨迹的**速度为 evo 1.38.0 Python API 的 19.29 倍，峰值内存低 62.8%**。

| 百万帧 TUM · 三轮中位数 | MoonEvo Native | evo Python API |
|---|---:|---:|
| 进程总耗时（含启动、读入） | **4.02 s** | 77.50 s |
| 其中三项指标计算 | **1.33 s** | 33.33 s |
| 峰值工作集 | **576 MiB** | 1,548 MiB |

测试使用已配对的参考与估计轨迹，计算原始 APE、相邻帧 RPE 和刚体配准后 APE 的平移误差。另测常规 CLI，含关联、诊断和报告，关闭逐样本导出后为 **9.07 s**。速度比仅适用于上述预配对测试。

[完整结果与复现命令](benchmark.md) · [逐轮计时](suite-runs.csv) · [交互报告（下载后打开）](benchmark.html) · [精度验证](#验证)

## English quick start

[Replay the MILUV three-drone experiment](https://mrzhao2018.github.io/MoonEvo/#miluv) without uploading files. Compare independent and cooperative localization against motion capture, select any of the three drones or pairs, and jump to the biggest improvement or regression. The sample contains offline estimates. MoonBit recomputes their errors locally in the browser.

Install [MoonEvo on Mooncakes](https://mooncakes.io/docs/Mrzhao2018/moonevo) with `moon add Mrzhao2018/moonevo@0.1.1`. The [two-robot example](../README.mbt.md) runs without any input files and prints engine version `1.1.0` and a separation RMSE of 0.20 m.

**[Open MoonEvo Studio online](https://mrzhao2018.github.io/MoonEvo/)** in a WasmGC-capable browser. Trajectory files stay on your device. [Download v1.1.0](https://github.com/Mrzhao2018/MoonEvo/releases/tag/v1.1.0) for the standalone HTML or Windows x64 bundle. The CLI, Studio and Mooncakes library 0.1.1 use the same evaluation engine.

**One million pre-paired poses in 4.02 s.** MoonEvo Native ran **19.29×** as fast as the evo 1.38.0 Python API with **62.8% less peak working set** on our Windows host. This [three-run benchmark](benchmark.md) includes startup, TUM input and three translation metrics. [Raw timings](suite-runs.csv)

MoonEvo evaluates individual trajectories, relative poses and formation geometry in MoonBit. Run `moon update`, `moon build browser --target wasm-gc --release` and `node browser/build.cjs`. Open `out/MoonEvo-Studio.html` in a WasmGC-capable browser. Start with your own files or choose the corridor in **浏览案例**, then select **演示导览** to replay the peak, inspect affected pairs and compare with a synchronized baseline. Choose a built-in experiment or drop one UTF-8 file per side. CSV uses integer nanoseconds and TUM uses decimal seconds. Positions are in metres and quaternion order is xyzw. Computation stays on the device.

Download the **MoonEvo-Windows-x64** artifact from [Actions](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) for the [portable CLI](portable.md). See the [developer guide and benchmarks](developers.md) for local MoonBit integration and chunked export.

On Linux or macOS with MoonBit and a C compiler, run `moon update` and then `moon run cmd --target native --release -- eval --config examples/pair.json --out out/pair`. Check `out/pair/report.md` for a separation RMSE of 0.20 m. On Windows x64 with MSVC, run `./scripts/check.ps1 -Out out/check` in PowerShell. See the [sample configuration](../examples/pair.json) and [library example](../api_test.mbt).
