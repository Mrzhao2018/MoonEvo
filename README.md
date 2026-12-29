# MoonEvo

[![Native + WasmGC](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml/badge.svg)](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) [![License](https://img.shields.io/badge/license-Apache--2.0-18665c)](LICENSE)

**用 MoonBit 评估机器人轨迹和多机协同。** 同一套算法可以在浏览器本地、命令行和其他 MoonBit 项目中运行。

**[在线体验 MoonEvo Studio](https://mrzhao2018.github.io/MoonEvo/)** · **[直接回放 MILUV 三机实飞](https://mrzhao2018.github.io/MoonEvo/#miluv)** · [Mooncakes 核心库](https://mooncakes.io/docs/Mrzhao2018/moonevo) · [v1.1.0 发布说明](docs/1.1.0.md)

[下载 v1.1.0](https://github.com/Mrzhao2018/MoonEvo/releases/tag/v1.1.0) · [Windows x64 便携包](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/MoonEvo-1.1.0-Windows-x64.zip) · [离线 Studio](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/MoonEvo-Studio.html) · [SHA-256 校验值](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/SHA256SUMS.txt)

在 MoonBit 项目中运行 `moon add Mrzhao2018/moonevo@0.1.1`，按[双机示例](README.mbt.md)复现 **0.20 m** 的间距误差。Mooncakes 核心库 0.1.1、CLI 和 Studio 均使用评估引擎 1.1.0。

[Studio 第三方许可与声明](https://mrzhao2018.github.io/MoonEvo/#licenses) · [moonbitlang/core 许可副本](third_party/moonbitlang-core/LICENSE) · [上游 NOTICE](third_party/moonbitlang-core/NOTICE)

[浏览器快速开始](#浏览器快速开始) · [原生工具](#原生工具) · [算法与数据格式](docs/methods.md) · [MILUV 实验](docs/miluv.md) · [路线图](ROADMAP.md) · [English](#english-quick-start)

### MILUV 三机实飞 · 加入机间测距，定位更准吗？

**[打开交互回放 ↗](https://mrzhao2018.github.io/MoonEvo/#miluv)**　无需安装或导入文件。白色是动捕真值，橙色是独立定位，青色是协同定位。拖动三维图旋转视角，点击误差曲线逐帧核对。

在同一段 28 秒的飞行中，MoonBit 先用固定锚点测距和高度逐机定位，再加入机间测距联合求解。三架飞机各有 280 个共同评估时刻，直接在动捕世界系评分。

| 全程 RMSE | 独立定位 | 协同定位 | 降幅 |
|---|---:|---:|---:|
| 全队三维位置 | 15.75 cm | 12.33 cm | **21.73%** |
| 三对飞机的间距 | 13.53 cm | 6.73 cm | **50.29%** |

[![MILUV 三机实飞回放，29 秒时 1 号机与 3 号机的间距误差从 44.62 cm 降到 5.45 cm](docs/studio-miluv.png)](https://mrzhao2018.github.io/MoonEvo/#miluv)

1. 打开案例，先看 **40.0 秒的 2 号机**。位置误差从 81.49 cm 降到 19.06 cm。点 **偏差图** 可以分辨水平偏移和高度误差。
2. 切到 **机间距离 → 1 ↔ 3 → 改善最多**，跳到图中的 29.0 秒。再点 **变差最多**，查看协同定位在 35.6 秒的表现。全程有 219 帧的机对间距均方误差更小，也有 61 帧更大。
3. 选 **独立定位** 或 **协同定位** 进入工作台，保留当前时刻和指标。也可以下载双实验项目，在离线 Studio 的 **实验项目** 中打开。

定位使用离线滑窗，浏览器用 MoonBit WasmGC 复算误差。结果仅代表这段飞行。[实验方法与复现](docs/miluv.md) · [逐机和机对结果](docs/miluv-localization.json) · [数据来源与 CC BY 4.0 许可](examples/miluv/README.md)

**[换一段飞行，还能改善吗？](docs/miluv-suite.md)** 用同一套参数检查了 15 次三机双标签实飞。11 次可评分飞行的全队位置和机间距 RMSE 都下降了，按每次共同飞行段计算，降幅中位数分别为 **30.77% 和 58.79%**。另 4 次的测距太稀，1 秒窗口无法同时定位三机。报告保留了单机变差的反例和测高异常对结果的影响。[逐场数据 CSV](docs/miluv-suite.csv)

### 百万帧配对评估 · 4.02 秒

在同一台 Windows 电脑上，MoonEvo Native 处理百万帧合成轨迹的**速度为 evo 1.38.0 Python API 的 19.29 倍，峰值内存低 62.8%**。

| 百万帧 TUM · 三轮中位数 | MoonEvo Native | evo Python API |
|---|---:|---:|
| 进程总耗时（含启动、读入） | **4.02 s** | 77.50 s |
| 其中三项指标计算 | **1.33 s** | 33.33 s |
| 峰值工作集 | **576 MiB** | 1,548 MiB |

测试使用已配对的参考与估计轨迹，计算原始 APE、相邻帧 RPE 和刚体配准后 APE 的平移误差。另测常规 CLI，含关联、诊断和报告，关闭逐样本导出后为 **9.07 s**。速度比仅适用于上述预配对测试。

[完整结果与复现命令](docs/benchmark.md) · [逐轮计时](docs/suite-runs.csv) · [交互报告（下载后打开）](docs/benchmark.html) · [精度验证](#验证)

## 浏览器快速开始

1. 用支持 WasmGC 的浏览器[打开在线 Studio](https://mrzhao2018.github.io/MoonEvo/)。无需安装，轨迹文件在浏览器本地处理。离线使用可下载 [MoonEvo-Studio.html](https://github.com/Mrzhao2018/MoonEvo/releases/download/v1.1.0/MoonEvo-Studio.html)，直接打开。也可以按下方命令从源码生成。
2. 选择 **轨迹评估**，把参考和估计分别拖入左侧。可用 [truth.tum](examples/tracks/truth.tum) 和 [full.tum](examples/tracks/full.tum) 练习。确认识别出的格式，点击 **开始分析**，点击误差曲线核对原始行，再导出结果。
3. 点击 **新分析 → 算法对比**，用同一份真值，同时选择 full.tum 和 [partial.tum](examples/tracks/partial.tum)。检查共同帧数与缺测，框选路段重新比较。
4. 选择 **编队分析**，导入 [reference.csv](examples/reference.csv) 和 [estimate.csv](examples/estimate.csv)。每侧一个文件，按 robot_id 区分成员。查看最近机间距、逐机误差和机间矩阵，无需四领机模板。

没有数据时可下载首页的格式模板，或在 **浏览案例** 里选择十机窄道。点击 **演示导览** 从头播放，在峰值暂停后查看机间矩阵、同步组和结论。可按 Esc 退出。

![MoonEvo Studio 十机穿越窄道，9 号机在 4.60 秒出现最大横向偏差](docs/studio-browser.png)

在空间图点 **透视 3D** 切换投影，拖动旋转，滚轮缩放。点 **跟随** 让镜头跟随所选成员的参考轨迹，点 **俯视 XY** 切回正交俯视。左下角显示世界轴。估计文件含姿态时，选中成员旁的红、绿、蓝轴分别表示机体 X、Y、Z，配准视图同步旋转机体轴。轴长仅作示意，距离以数值为准。

队形视图跟随参考中心，默认只标注选中的成员。多个成员位于同一空间点时，点击同位标记可轮换选中，也可通过下方成员列表选择。播放时仅在相邻且相隔不超过 100 ms 的有效位置之间补绘画面。暂停、逐帧、指标与导出均使用实际评估帧。

工作台在 Web Worker 内运行 HTML 内嵌的 MoonBit WasmGC 模块。无需服务器，页面不上传轨迹。导出的报告可能包含原始行号和数据来源。

### v1.1.0 · 实验诊断、标注与片段对比

从 v1.0.0 升级时请保留项目原件。旧版 Studio 另存项目时会丢失新版标注和选段。[升级与兼容性说明](docs/compatibility.md#从-v100-升级)

导入时可直接取消。解析或复算失败时，原实验、播放帧和标注都会保留。首页点 **返回当前结果** 继续复盘，导入弹窗内点 **重置输入** 只清空待分析的文件和设置。

**键盘回放**　聚焦时间轴，按空格播放或暂停，← / → 逐帧检查，Shift + ← / → 每次跳 10 帧，Home / End 跳到首尾。按 **?** 查看快捷键。算法对比使用同一套操作。

导入参考和估计文件后，先点 **检查数据**，即可核对成员编号、时间范围和采样间隔。预检不会替换当前结果，即使两侧时间范围不重叠也可以检查。完成评估后打开 **数据诊断**，面板会优先选中需关注的成员，分别列出完整输入、全程配对和评估窗口中的问题与核查建议。点 **定位缺口** 可跳到下一段不可用的评估帧。查看建议不会改动参数。

在 **浏览案例 → 采样时差还是动作滞后？**（异步变道）中，参考与估计的时间范围几乎完全重叠，但 240 帧中只有 230 帧可用。估计轨迹有一个 548 ms 的长间隔，窗口内有 10 帧缺少估计值。点 **定位缺口** 可直接跳到第 9 秒。诊断结果可导出 JSON，也随原生和浏览器的 `summary.json`、`report.md` 一起生成。[字段说明](docs/methods.md#输入数据质量) · [公开轨迹诊断验收](docs/diagnostics-validation.md)

在同一面板切换到 **时间偏移**，点击 **扫描偏移**。异步变道案例默认比较 −300 到 +300 ms 的 13 个候选。在共同有效的 206 帧上，0 ms 的位置 RMSE 为 0.251 m，−200 ms 为 0.176 m。点击曲线上的候选值可查看覆盖率与估计总偏移，展开 **逐项对照** 可核对各自和共同帧的误差。运动滞后也会造成这个差异，不能直接据此校准时钟。[扫描方法与限制](docs/methods.md#时间偏移分析)

#### 一段异常对整场实验的影响有多大？

在 **浏览案例** 中打开 **谁没跟上队形收拢？**（十机穿越窄道），在误差曲线上横向拖选，或点 **片段分析**，输入第 **81–151 帧** 并重算。片段覆盖 4.000–7.500 s，计入首尾共 71 帧。全队原始位置 RMSE 在片段内为 **0.1260 m**，全程为 **0.0583 m**。在仿射留出误差表中，9 号机的峰值为 **0.6356 m**。点击峰值回到第 4.600 秒，或点 **回放片段** 看完整过程。

同样的操作适用于单机轨迹、编队和机间矩阵。异常时间轴中的 **分析此段** 可直接打开对应范围。结果沿用原配准，支持导出片段 JSON。保存本地实验项目时会一并记住选区。[边界与计算方法](docs/methods.md#实验片段分析)

#### 标注正常、异常和恢复阶段

在 **片段分析** 中点 **＋ 标注此段**，填写名称、类别和备注。也可以打开曲线下方的 **实验标注**，记录当前单帧或直接输入起止帧。点击彩色标注带可重看对应片段。标注只记录人工观察，分析阈值和自动识别的事件保持不变。

对本地实验，完成标注后再点 **加入项目** 并下载项目。内置案例和本地实验都可从标注列表导出独立的 `annotations.json`，再次打开同一输入后导入。[标注格式与校验](docs/methods.md#实验标注)

#### 比较同一次实验的多个阶段

在十机窄道案例中，依次标注 **1–40 帧**（正常巡航）、**81–151 帧**（收拢滞后）和 **160–221 帧**（恢复）。在 **标注列表** 中勾选三段，点 **对比所选**，选择正常巡航作基准。全队原始位置 RMSE 依次为 0、0.1260 和 0 m。把分析对象切换成 9 号机，收拢阶段的 RMSE 为 **0.3985 m**。点峰值可直接回到偏差最大的一帧。

一次可以比较 2–6 段。支持切换指标、成员或机对、基准片段和统计量，导出当前对照 CSV 或含多项指标的 JSON。各段独立统计，注意样本覆盖和选区重叠。[对比方法与导出字段](docs/methods.md#多片段对比)

### 保存和复算实验项目

在 Studio 中完成本地分析后，打开顶部的 **实验项目**。一个项目可以包含多次轨迹评估、编队分析和算法对比。

1. 填写项目名称、实验名称和备注，点 **加入项目**。同一份参考和配置下有多次试验时，点 **批量加入估计文件**，一次选择多份同格式日志。每份单独验证，整批通过后才加入。
2. 点 **下载项目** 保存 `.moonevo.json`。加入项目只保存在当前页面内存里。文件用明文保存原始轨迹、文件名、配置及备注，分享前请检查敏感信息。单份输入最多 16 MiB，一个项目最多 24 次实验、128 MiB。
3. 下次打开 Studio，点 **实验项目 → 打开项目文件**。可同时选择多个项目合并到本页，重名实验自动编号。点 **复算** 重新计算，恢复指标和播放帧。Studio 还会记住轨迹、编队或矩阵面板，以及矩阵中选中的机对方向和指标。算法对比会恢复配准方式和时间选区。
4. 勾选 2–4 次轨迹或编队实验，点 **对比所选**。系统复算后检查实验兼容性，在共同有效时间戳上比较。一次算法对比已经包含多份估计，单独复算即可。

项目记录已成功计算的输入。浏览器不自动保存文件，内置案例、相机角度和临时对比组不写入项目。

### 单机 SLAM · 配准后还剩多少漂移？

在首页点击 **浏览案例**，选择回环漂移。这条 24 秒的合成轨迹有 25% 的整体放大、坐标系偏移和一段局部形变。Sim(3) 配准将位置 RMSE 从 **3.346 m 降到 0.323 m**，第 15 秒仍有约 **0.95 m** 偏差。

![回环示例的原始轨迹与 Sim(3) 校正结果、位置误差着色和六自由度分量](docs/studio-slam.png)

- **配准前后** 同步旋转和缩放，左右独立取景。点击估计轨迹跳到对应帧。两侧位置误差共用色标，以配准后 P95 封顶，最低 1 mm。无可用配准时采用原始 P95。
- **六自由度误差** 可独立切换原始或配准后的分量。平移用参考世界系，旋转用参考机体系的旋转向量。点击任一曲线同步播放位置，或导出分量 CSV。
- **局部尺度漂移** 比较不同滑动窗口内的累计路程，可定位最大绝对偏差、导出窗口 CSV。它也受噪声及路径形变影响，不能单独证明尺度估计错误。

### Studio · 算法对比

在普通版点击 **算法对比**，用「回环缺测」比较两条合成轨迹。切换 SE(3) 和 Sim(3)，观察校正尺度后的排名变化。B 在最难的回环段缺测 45 帧，评分表同时给出每组自身误差、覆盖率和共同样本误差。位置 APE 的共同样本为 436 / 481 帧。

在真实数据版点击 **算法对比 · KITTI**，或在浏览器打开的 HTML 地址末尾加 `#compare`，直接进入 ORB 与 S-PTAM 的对比。

![KITTI 00 双算法同步回放、局部偏差、分段 RMSE、经验累积分布和箱线图](docs/studio-algorithms.png)

1. 点击轨迹或误差曲线跳转。拖动旋转，按住 Shift 拖动平移，滚轮以指针为中心缩放。宽屏圆窗以当前参考点为中心，放大投影平面中的位置差，倍数随偏差变化。点击图例只影响轨迹显示，评分仍包含所有算法。
2. 选择指标。原始误差和 RPE 保留各自的计算定义，地图使用顶部选定的配准。点击分段柱查看该段共同样本中最大的误差。按参考累计里程均分为至多六段，静止时按帧分段。RPE 归入窗口终点所在段。
3. 在误差曲线上悬停可预览位置，横向拖选至少三帧会放大路段。MoonBit 沿用全程拟合的变换，在选区内重新计算误差、分布和覆盖率，RPE 窗口不跨选区起点。点击「恢复全程」撤销选择。
4. CDF 和箱线图只统计共同样本。箱体为第 25–75 百分位，白线为中位数，须线延伸至最小值与最大值。切换到 **科研报告** 可导出 Markdown、CSV、JSON 和误差曲线、CDF 和箱线图的 SVG。报告页可切换数据来源、矢量图预览和 Markdown 源码。
5. 点击 **＋ 多文件**，选择一份参考和 2–4 份估计，每份一个机器人。先完成时间偏移和外参校正，输入相同时间基准的文件。支持 CSV、TUM、KITTI 和 EuRoC，按参考时间一对一配对。每份 ≤ 16 MiB，参考帧数 × 算法数 ≤ 40,000。大文件、有界插值、自定义拟合或评估窗口请用 [compare-tracks](#一份真值对比多种算法)。

主实验和算法对比各自保留数据和播放位置。**实验总览** 可点击成员跳转原始误差峰值。**实验对比** 继续用于多机实验与编队指标。

### 回放 KITTI 和 EuRoC 实测轨迹

按下方「从源码生成工作台」构建 Wasm 后，运行 `python validation/studio_public.py`（Python 3 标准库 + Node.js）。首次构建从 [evo 测试数据](https://github.com/MichaelGrupp/evo/tree/d50976ebc62cbcc8c962b1137ac02fb7e903b914/test/data) 下载指定文件并核验 SHA-256，之后可复用本地缓存。双击 **`out/MoonEvo-Public.html`** 即可断网使用。常规版不内嵌这些数据。

在「实验」中选择轨迹，画面会停在配准后位置误差最大的帧。切换 SE(3) 和 Sim(3)，观察允许全局缩放后位置 RMSE 的变化。

| 轨迹 | 匹配帧 | SE(3) | Sim(3) |
| --- | ---: | ---: | ---: |
| KITTI 00 · ORB | 4,541 | 1.3034 m | 0.9377 m |
| KITTI 00 · S-PTAM | 4,541 | 3.7385 m | 3.6353 m |
| EuRoC V1_02 | 794 | 0.0917 m | 0.0838 m |

KITTI 按行配对，默认从 XZ 平面看行车路线。两组估计共用真值，可分别加入「实验对比」查看原始位置误差。EuRoC 估计时间舍入到最近的纳秒，重复时间保留第一条，807 条剩 803 条。按 10 ms 容差匹配最近真值后得到 794 帧。[对标报告](docs/benchmark.md) 保留重复项，共 798 对，两者统计样本不同。

### 导入公开数据

Studio 可以分别选择参考与估计格式。CLI 在 JSON 的 reference 和 estimate 条目中设置 `format` 和同一机器人 `id`（例如 A）。

- `kitti` 读取按行展开的 3×4 位姿矩阵，每行 12 个数。两侧均须为 KITTI，从第 0 帧按名义 10 Hz 生成时间。速度与滞后仅供参考。
- `euroc` 读取 EuRoC 的 17 列状态真值 CSV，保留整数纳秒，输入四元数顺序为 wxyz。可搭配 `tum` 估计文件，时间须严格递增，使用十进制秒，最多九位小数。

### 尺度和旋转误差

在 Studio 的导入面板选择 **共享 Sim(3)**，或把 CLI 配置的 `alignment` 设为 `"sim3"`。所有机器人共用一个正尺度和刚体变换，按 `R × (scale × p) + t` 将估计位置变换到参考系。尺度见 `alignment.json` 的 `transforms.sim3.scale`。原始误差、间距和 RPE 保留输入尺度。单目轨迹可同时查看原始和配准后误差，检查实际尺度偏差。

选择 **旋转 APE / RPE** 或在 `eval` 命令末尾加 `--rotation`。角度以度为单位，按机器人输出原始姿态、配准后姿态和间隔 `step` 帧的相对姿态误差。缺少姿态时标为不可用。Studio 的空间轨迹随配准指标切换，间距和编队分析仍使用原始位置。

### 对齐 evo 的时间配对规则

单机数据可在 Studio 的「时间关联与配置」中选 **evo 近邻**，或用 `moonevo eval --config job.json --out result --evo-sync --rotation`。使用较短序列查询最近邻，等长时使用估计序列，允许复用另一侧样本。默认仍按参考轴一对一匹配。两种模式都要求每条输入流的时间严格递增。

例如对照 10 ms 容差的实验，将配置里的 `tolerance_ns` 和 `max_span_ns` 都设为 `"10000000"`。兼容模式只保留成功匹配的时刻，RPE 按匹配后的序列计算。与插值互斥，详见[配对与报告约定](docs/methods.md)。

### 从矩阵读出异常

![4.60 秒时第 9 行和第 9 列出现相对位置偏差](docs/studio-guide.png)

在峰值帧，矩阵有 18 个亮格，正反两个方向合并后是 9 个机对。切到对照页，查看单机和整组的区别。9 号机全程留出 RMSE 为 18.45 cm，六架跟随机按序列等权汇总后为 7.53 cm。

### v1.0.0 · 实验项目与兼容性检查

[兼容性与验收步骤](docs/compatibility.md) · [MoonBit 示例](docs/developers.md)

- 播放中直接切换 0.5×、1×、2×。导入 JSON 会立即锁定由配置决定的参数，清空后恢复编辑。
- 多实验对比先检查各自的明细和摘要。出现不一致时，用同一次运行生成的完整目录重新对比。
- 配置错误、无效事件阈值或没有评估帧时，库会在调用明细回调前报错。

### v0.9 · 批量评估与 MoonBit 接入

同一构建的 **MoonEvo-Windows-x64** 包含命令行、离线 Studio 和双机示例。[解压试跑](docs/portable.md)无需安装 MoonBit。十机各一万帧、45 个机对的完整导出测试中，峰值工作集从约 1.25 GiB 降至 149 MiB。只需要报告时可在 eval 命令末尾加 `--no-samples`，省去约 303 MB 明细。后续需要 compare 时请保留明细。

[MoonBit 接入与性能复现](docs/developers.md) · [原始测量记录](docs/benchmark-v09.csv)

### v0.8 · 区分采样时差与运动滞后

选 **单机 · 异步变道**，打开 **采样质量与控制表现**。参考与估计的配对时差最多 9 ms，Y 轴运动却滞后 400 ms。点击紫色缺测段查看 9.00–9.50 秒的断流，再点时移按钮回到估计所用的横向运动段。

![异步变道的采样与有效时移窗口](docs/studio-sampling.png)

- [TUM RGB-D 与 evo 逐帧对照](docs/tum.md) 覆盖两组公开参考与估计轨迹，共 2959 个匹配位姿。两边分别拟合刚体变换，逐帧核对平移 APE 和 RPE。
- [MILUV 异步丢帧实验](docs/miluv.md#v08-异步采样与丢帧实验)给公开动捕轨迹注入三种时移，每组 9 个轴中 8 个有结果，另一个留空。

### 从超限事件跳回现场

**异常时间轴** 默认按 0.10 m 的原始位置误差检测。点击开始、峰值或恢复按钮，查看对应成员的轨迹与原始行。输入新的跟踪阈值并点击 **重新分析**，即可用当前结果对应的轨迹和配置更新事件及报告，保留播放位置和成员筛选。在 **新分析** 中更换或清空文件后，点 **返回当前结果** 仍可这样复算。新阈值会沿用于本页后续分析，与最小机间距提醒相互独立。

![9 号机在 2.95 秒首次超限，6.30 秒回到阈值内](docs/studio-events.png)

展开 **采样质量与控制表现**，点击 9 号机的 Y 轴时移。程序选取了 2.10–5.90 秒的参考运动段，从位置增量估计出 1.20 秒滞后。该值恰好与合成实验的预设一致。实际日志还需核查时钟与采样条件。

![各成员的速度、加速度与分轴时移](docs/studio-control.png)

右上角 **导出** 提供 Markdown、事件 CSV、LaTeX 表格、SVG 概览、完整 JSON 和逐帧 CSV。在 **实验对比** 中可另存共同样本的 Markdown 表格。详见[诊断定义与限制](docs/diagnostics.md)。

### 编队变形时，怎样找出掉队的飞机？

十架飞机以 0.75 m/s 向宽 2.4 m 的通道前进。四架领机控制横向收拢，六架跟随机的目标在四面体各边的中点。合成实验只改动一处，让 9 号机比计划晚 1.2 秒开始收拢。这个延迟是预设值，评估器计算的是位置偏差。

| 时间 | 在 Studio 里看什么 |
|---|---|
| 2.00 s | 领机开始收拢，9 号机仍沿原来的航线飞行。 |
| 4.60 s | 9 号机偏离目标 63.6 cm。切到 **机间矩阵** 查看相对位置，受影响的机对集中在第 9 行和第 9 列。 |
| 7.20 s | 9 号机赶上计划，留出残差回到零。 |
| 10.00 s | 队宽从 4 m 收到 1.6 m，四架领机依旧保持立体结构，左右各余 40 cm。 |
| 18.00 s | 全队通过出口，恢复原队宽。 |

![机间相对位置误差集中在 9 号机所在行列](docs/studio-matrix.png)

打开 **实验对比**，选择 **仿射留出**。比较同步收拢和延迟收拢两组的 2400 个共同样本。9 号机全程的留出 RMSE 约为 18.45 cm，其余五架跟随机接近零。

![六架跟随机的共同帧对比](docs/studio-compare.png)

**复现与边界**　[MoonBit 生成器](fixtures.mbt) 按 20 Hz 生成 400 帧。队形中心从 x = −7.5 m 出发，侧墙覆盖 |x| ≤ 1.5 m、|y| ≥ 1.2 m 的区域。横向半宽用五次平滑函数从 2 m 缩至 0.8 m（2–6 秒），14–18 秒展开。9 号机仅在收拢阶段滞后 24 帧。[逐帧检查](validation/wasm.cjs) 得到最小机间中心距约 1.10 m，机体中心到侧墙最近 0.40 m。以上为合成质点轨迹，未建模机体尺寸、气流或控制器动力学，不能据此判断实飞安全性。

**设计参考**　[Zhao（2018）](https://shiyuzhao.westlake.edu.cn/8-2018TACAffine.pdf) 讨论了如何通过仿射变换连续改变队形。[Zhou 等（2025，预印本）](https://arxiv.org/abs/2509.18636) 将可变形结构用于狭窄环境的编队规划。这里借鉴了连续形变和通道约束的思路，几何参数与延迟由 MoonEvo 自行设定，未复现论文的控制或避障算法。

另可切换 **退化实验 · 压平**，观察 12 秒时留出残差接近零、领机结构却从三维降至二维的情形。该例允许机体中心重合，仅用于检验几何退化。**双机 · 等距转向** 则演示了间距不变时的方位偏差。

对比自己的实验时，每次分析后进入 **实验对比**，命名并点击 **加入当前结果**，再导入下一组。最多保留四组，可更换基准、导出对比 JSON。手动加入的结果保留在本页内存中，清空对比或刷新页面即可移除。请使用相同任务、坐标系、时钟和可比的参考轨迹。浏览器与 CLI 共用 MoonBit 的 `compare_reports`，按每条序列的共同有效时间戳计算 RMSE。

### 输入自己的轨迹

| 格式 | 时间与字段 |
|---|---|
| 多机 CSV | 首行 `t_ns,robot_id,x,y,z`，可追加 `,qx,qy,qz,qw`。时间为十进制整数纳秒 |
| 单机 TUM | 每行 `time x y z qx qy qz qw`，空格分隔，十进制秒，最多 9 位小数 |

可先用仓库里的 [reference.csv](examples/reference.csv) 和 [estimate.csv](examples/estimate.csv)。位置单位为米，各机时间严格递增，两侧 ID 集合一致。直接比较原始位置时须统一世界系和时钟。

- 默认按 ID 字符串升序取第一台的参考时间轴，精确匹配。**时间关联与配置**中可设置估计时间偏移和近邻容差（纳秒），容差同时限制参与计算的时间跨度。填写正的插值上限会改用有界线性插值与姿态 SLERP，不外推。
- [配置 JSON](examples/pair.json) 可指定锚机、机对、配准模式、编队模板及评估窗口。导入配置后由其指定格式、偏移和容差，文件内容仍来自手动选择。无配置时来源列默认使用 `reference.csv` 和 `estimate.csv` 这两个逻辑名称。
- 工作台每侧接收一个 UTF-8 文件，每文件最多 16 MiB，最多 64 台机器人。锚机帧数 × (8 × 机器人数量 + 4 × 机对数量 + 20) 不超过 500,000。数据过大时请缩短输入片段、指定机对或使用 CLI。
- 空间图显示参考与原始估计位置。配准后的统计、机间误差和缺测情况见曲线与表格。多文件批处理、一次扫描全部成员和已有报告目录对比使用原生 CLI。

### 从源码生成工作台

在仓库根目录使用 MoonBit 和 Node.js（本地验证使用 Node.js 22）。

```sh
moon update
moon build browser --target wasm-gc --release
node browser/build.cjs
```

生成的 `out/MoonEvo-Studio.html` 可以单独复制。源码模板 `browser/index.html` 需先通过构建脚本嵌入计算模块。

要生成与 GitHub Pages 相同的三机实飞版，构建 Wasm 后运行 `node browser/build.cjs out/pages/index.html --miluv`。直接打开生成的 HTML 即可离线体验。普通构建和 v1.1.0 离线发行包均不内嵌 MILUV 轨迹。

## 原生工具

### Linux 和 macOS

安装 [MoonBit](https://www.moonbitlang.com/download/) 和系统 C 编译器后，在仓库根目录运行以下命令。输出目录应为空或不存在。

```sh
moon update
moon run cmd --target native --release -- eval --config examples/pair.json --out out/pair
moon run cmd --target native --release -- compare-tracks --config examples/tracks/job.json --out out/tracks
```

打开 `out/pair/report.md`，双机间距 RMSE 应为 0.20 m。再看 `out/tracks/scores.csv` 中的 `ape_m`。Full 的全程 RMSE 约为 0.378 m，在两条轨迹的共同帧上接近 0 m。原因是 Partial 恰好缺少偏差最大的那一帧。[复现实验与跨平台检查](docs/compatibility.md#跨平台检查)

### Windows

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

### 四个可复现实验

| 示例 | 观察要点 |
|---|---|
| 异步变道 `timing` | 240 帧中有效配对 230 帧，前 180 帧为最长连续段，取两侧重叠时间得到 179 个网格点 |
| 双机间距 `pair` | 逐机配准 RMSE 接近 0，共享配准为 0.10 m，原始间距偏差为 0.20 m |
| 等距转向 `direction` | B 同时转动机头，6 秒后 A → B 和 B → A 的相对位置误差分别为 1.414 m 和 0 m |
| 十机编队 `tetra` | 5–7 秒 9 号机偏移 12 cm，12–16 秒队形降维，17–18 秒领机缺测 |

![十机编队的合成验证](docs/tetra.svg)

专用回放支持空间旋转、逐帧定位和机间矩阵。仅含位置的十机示例比较世界系向量，不推断机体姿态。间距阈值只检查采样时刻。实飞复盘的矩阵使用各机目标，报告中的编队间距则从领机计划推算。

### 一份真值对比多种算法

在 Windows 便携包中运行以下命令，或将可执行文件替换为本地构建的 CLI。

~~~powershell
.\moonevo.exe compare-tracks --config examples/tracks/job.json --out tracks
~~~

打开 `tracks/scores.csv`，先看 `ape_m` 的覆盖率、各自有效样本 RMSE 和共同样本 RMSE。[示例](examples/tracks/job.json) 中 Full 跟踪了全部 7 帧，有一帧偏差 1 m。Partial 恰好漏掉这帧，且尺度放大了一倍。两者都用共同的 6 帧分别拟合 SE(3)。

| 算法 | 覆盖率 | 各自有效帧 RMSE | 共同帧 RMSE |
|---|---:|---:|---:|
| Full | 7/7 | 0.378 m | ≈ 0 m |
| Partial | 6/7 | 1.563 m | 1.563 m |

把配置里的 `alignment` 改为 `sim3`，换一个输出目录重跑。两者共同帧 RMSE 都接近零，但 Partial 的覆盖率仍然较低。直接比较全程 RMSE 会忽略漏帧的影响。

- 配置包含一份 `reference` 和至少两份 `estimates`，每份文件只含一条轨迹，`id` 须对应文件中的机器人，估计侧 `source` 用作唯一算法名。路径相对配置文件。支持 CSV、TUM、EuRoC，KITTI 需全部按行配对，名义 10 Hz。确认所有轨迹描述同一刚体、使用相同校正时钟，并已处理传感器外参。
- 默认顺序配对且不复用。可调整 `tolerance_ns`，或将其保持为零并追加 `--interpolate-ns MAX` 做有界插值。先在完整参考时间轴配对，再应用独立的 `fit_ns`、`eval_ns` 左闭右开纳秒窗口，空数组表示全程。配准选 `none`、`se3` 或 `sim3`。共同拟合点过少或共线时配准报错。
- `tracks.json` 保存变换、拟合时刻、评估时刻和逐帧值。每个指标独立计算交集，`common_indices` 是 `times_ns` 的零基索引。缺值为 null。RPE 以 `step` 个参考帧间隔为窗口，前 step 帧不计入分母，窗口不跨未匹配帧。缺少姿态时不计算旋转误差和机体系 RPE。`rpe_m` 保留原始尺度，Sim(3) 另给 `scaled_rpe_m`。
- MoonBit 可直接调用 [compare_tracks](tracks.mbt)，先自行应用时间偏移。此功能保留逐帧数组，内存随算法数与参考帧数的乘积增长。原有 `compare` 仍用于比较已生成的多机实验目录。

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

使用 `moonc 1.0.0-rc3` 验证。安装命令和导入路径区分大小写。

```sh
moon update
moon add Mrzhao2018/moonevo@0.1.1
```

在 `moon.pkg` 的导入列表中加入 `"Mrzhao2018/moonevo" @e`。[空项目完整示例](README.mbt.md)自带 201 帧轨迹，无需下载数据集。运行后应看到引擎版本 `1.1.0` 和约 0.20 m 的间距 RMSE。

两份 CSV 文本可直接调用 `@e.evaluate_text(ref, est)`，TUM 文本另传 `tum_id="U"`。默认精确匹配，不做空间配准。参见[独立项目示例](docs/developers.md)。

核心包 `Mrzhao2018/moonevo` 不依赖文件系统。可直接传入内存轨迹，通过 `evaluate` 获取统计和配准结果，用逐行回调处理明细，或通过 `on_pose` 读取关联后的参考与估计位置。参见[公共 API 示例](api_test.mbt)、[接口清单](pkg.generated.mbti)和[计算约定](docs/methods.md)。

## 验证

[MoonEvo × evo 全面对照报告](docs/benchmark.md) · [离线交互页](docs/benchmark.html)（下载 HTML 后打开）

7 组公开轨迹、12,989 对位姿，共核对 155,050 个平移和旋转误差值。最大绝对差分别为 9.36 × 10⁻¹³ m、8.53 × 10⁻¹⁴ °。详见[逐项数值](docs/suite-accuracy.json)和[时间关联差异](docs/suite-sync.json)。

<details>
<summary>历次性能优化与早期基线</summary>

- [向量布局、分块解码与指标统计](docs/compact-benchmark.md) · [42 次原始记录](docs/compact-runs.csv)
- [CSV 和 TUM 解析器优化](docs/parser-benchmark.md) · [原始计时](docs/parser-runs.csv)
- [优化前的 evo 对照](docs/evo-benchmark.md) · [原始计时](docs/evo-runs.csv)

</details>

```powershell
# 先运行上面的原生检查和工作台构建
moon test . --target wasm-gc
node validation/wasm.cjs out/check
```

- 原生与 WasmGC 在四组合成实验和一组 CSV 配置上对照 112,037 行结果。时间戳、有效性、来源和缺测原因逐行比对，数值容差为绝对 1e-8 加相对 1e-8。
- [MILUV 三机验证](docs/miluv.md)逐帧核对传感器定位的三维位置与机对间距，提供[结果记录](docs/miluv-localization.json)和独立 SciPy 求解脚本。另用 2,517 个留出时刻比较两种动捕降采样步长的重建误差。
- [原生基线与独立数值验证](docs/validation.md)包含 NumPy、SciPy、evo 的复现命令及性能记录。

## English quick start

[Replay the MILUV three-drone experiment](https://mrzhao2018.github.io/MoonEvo/#miluv) without uploading files. Compare independent and cooperative localization against motion capture, select any of the three drones or pairs, and jump to the biggest improvement or regression. The sample contains offline estimates. MoonBit recomputes their errors locally in the browser.

Install [MoonEvo on Mooncakes](https://mooncakes.io/docs/Mrzhao2018/moonevo) with `moon add Mrzhao2018/moonevo@0.1.1`. The [two-robot example](README.mbt.md) runs without any input files and prints engine version `1.1.0` and a separation RMSE of 0.20 m.

**[Open MoonEvo Studio online](https://mrzhao2018.github.io/MoonEvo/)** in a WasmGC-capable browser. Trajectory files stay on your device. [Download v1.1.0](https://github.com/Mrzhao2018/MoonEvo/releases/tag/v1.1.0) for the standalone HTML or Windows x64 bundle. The CLI, Studio and Mooncakes library 0.1.1 use the same evaluation engine.

**One million pre-paired poses in 4.02 s.** MoonEvo Native ran **19.29×** as fast as the evo 1.38.0 Python API with **62.8% less peak working set** on our Windows host. This [three-run benchmark](docs/benchmark.md) includes startup, TUM input and three translation metrics. [Raw timings](docs/suite-runs.csv)

MoonEvo evaluates individual trajectories, relative poses and formation geometry in MoonBit. Run `moon update`, `moon build browser --target wasm-gc --release` and `node browser/build.cjs`. Open `out/MoonEvo-Studio.html` in a WasmGC-capable browser. Start with your own files or choose the corridor in **浏览案例**, then select **演示导览** to replay the peak, inspect affected pairs and compare with a synchronized baseline. Choose a built-in experiment or drop one UTF-8 file per side. CSV uses integer nanoseconds and TUM uses decimal seconds. Positions are in metres and quaternion order is xyzw. Computation stays on the device.

Download the **MoonEvo-Windows-x64** artifact from [Actions](https://github.com/Mrzhao2018/MoonEvo/actions/workflows/native.yml) for the [portable CLI](docs/portable.md). See the [developer guide and benchmarks](docs/developers.md) for local MoonBit integration and chunked export.

On Linux or macOS with MoonBit and a C compiler, run `moon update` and then `moon run cmd --target native --release -- eval --config examples/pair.json --out out/pair`. Check `out/pair/report.md` for a separation RMSE of 0.20 m. On Windows x64 with MSVC, run `./scripts/check.ps1 -Out out/check` in PowerShell. See the [sample configuration](examples/pair.json) and [library example](api_test.mbt).

## 项目与许可

项目源于作者的多机编队实验。合成示例由 MoonBit 生成。在线版另含 Shalaby 等人的 [MILUV v1](https://doi.org/10.25452/figshare.plus.28386041.v1) 派生轨迹，沿用 [CC BY 4.0](examples/miluv/README.md)。私人实飞日志和恢复脚本不随仓库分发。

[Apache-2.0](LICENSE) · [参与开发与 AI 辅助说明](CONTRIBUTING.md) · [后续工作](ROADMAP.md)
