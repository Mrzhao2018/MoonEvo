# 输入、算法和报告

## 输入数据质量

`trajectory_quality(cfg, reference, estimate)` 接收已解析、已应用配置时间偏移的轨迹。报告 `summary.json` 的 `quality.robots` 按成员和输入侧记录统计，覆盖完整输入，不受插值、配对、拟合和评估窗口影响。Studio 的导入预检允许两侧编号不齐，仍要求文件本身能通过解析和时间顺序检查。

- `first_ns`、`last_ns`、`period_ns`、`jitter_p95_ns`、`max_gap_ns` 和 `overlap_ns` 用十进制字符串保留纳秒精度。典型周期为相邻间隔的下中位数，`frequency_hz` 为其倒数换算到 Hz。
- 抖动 P95 取间隔偏离典型周期的绝对值，按升序取第 ⌈0.95 × 间隔数⌉ 个。少于两个间隔时该值为 null。`long_gaps` 统计严格超过 3 个周期的间隔，变频采样也可能触发，不能直接换算为丢帧数。KITTI 的时间来自帧号，`nominal_time` 为 true。
- `overlap_fraction` 为两侧起止时间的交集时长除以参考时长，参考时长为零或缺少一侧时为 null。实际有效覆盖率使用评估窗口内 `raw:<id>` 的 valid / total。evo 近邻模式的评估轴只保留成功配对，需同时检查 `sync` 中的覆盖和复用情况。

## 在内存中调用

在另一个包的 moon.pkg 中导入 `"mrzhao2018/moonevo" @moonevo`。下例没有文件读写。真实程序也可以直接构造公开的 Pose 和 Config。根包只依赖 MoonBit core。

```moonbit
fn pair_rmse() -> Double raise {
  let reference = @moonevo.parse(@moonevo.pair(false), "reference.csv")
  let estimate = @moonevo.parse(@moonevo.pair(true), "estimate.csv")
  let report = @moonevo.evaluate(
    @moonevo.example("pair"), reference, estimate,
    @moonevo.trace("", ""), fn(_row) { () },
  )
  report.metrics["shared:team"].rmse.unwrap()
}
```

最后一个回调按顺序接收 CSV 表头和每一行。在 [公共 API 测试](../api_test.mbt) 中可看到共同旋转和平移的完整调用。

## 配置

CSV、TUM 和配置 JSON 可带一个开头的 UTF-8 BOM。行号按原文件计数，文件内部的标记不会被剥除。


以 [pair.json](../examples/pair.json) 为完整范本，保留所有字段。十机模板可从 `demo tetra` 生成的 config.json 获取。

| 字段 | 规则 |
|---|---|
| reference / estimate | 文件描述数组。每侧同一机器人只出现于一个文件，ID 集合相同。path 相对配置文件，source 标识来源，frame 为公共坐标，clock 为修正后的共同时间基准。不同本地坐标应先用已知外参统一 |
| format / id | csv 从表内读取字符串 ID。tum、kitti、euroc 每文件一机，必须填 id |
| offset_ns | 每文件修正后的时间为原时间加有符号偏移。时间参数用十进制整数字符串，超出 Int64 报错 |
| anchor / tolerance_ns / max_span_ns | 参考锚机给出时间轴。每流独立按时间贪心取容差内最近的未用样本，等距取早，单调且不复用。再检查参加指标的参考和估计时间总跨度 |
| alignment | none、individual、shared、sim3 或 all（逐机和共享刚体）。保留 raw。all 下退化解记为 null 并给出警告。只请求一种配准且全部不可解时失败 |
| fit_ns / eval_ns | 空数组代表全时段，也可给两个时间字符串表示左闭右开区间。默认全程一次拟合，评估包含拟合样本 |
| step | RPE 的正整数步长，按原锚机帧索引计数，区间内任意无效帧都会阻断该段 |
| pairs | 空数组取所有无序对，或指定如 `[["A","B"]]`。重复对报错 |
| leaders / template / max_condition | 空领机列表禁用编队诊断。启用时指定四个领机 ID 和每机的 x、y、z 模板。模板条件数上限默认示例值为 1e8 |
| trace / checks | 常规输入均留空。实飞专用适配按本地导出的任务时刻关联原始行和回退事件 |

CSV 必须有表头 `t_ns,robot_id,x,y,z`，可整体追加 `,qx,qy,qz,qw`。简单逗号分隔，无引号或转义。ID 不能含逗号、引号、冒号、竖线、控制字符，保留 team、leaders、followers。TUM 每行 `timestamp tx ty tz qx qy qz qw`，支持空行、整行 # 注释、连续空白，超过九位小数拒绝。时间按每机严格递增，位置以米计。位姿为右手系 T_world_body，列向量，四元数按 xyzw 归一化。禁止无穷、NaN 和零四元数。

KITTI 每行是按行展开的 3×4 位姿矩阵。两侧均须为 KITTI，按数据行从零开始，每帧间隔 100 ms。时间来自名义帧率，不能用于确认真实延迟。旋转矩阵拒绝反射和明显的非正交输入，轻微舍入偏差通过极分解修正。EuRoC 读取 17 列真值 CSV，使用整数纳秒、位置和 wxyz 四元数，后九列检查数值后忽略。两种格式都支持空行和整行 # 注释。

## 可选评估模式

- `--evo-sync` 或库调用 `evo_sync=true` 仅适用单机、无插值、无实飞 trace。查询较短的一侧，长度相同查询估计侧，每次独立选取容差内最近时间，等距取较早一条。保留匹配后的查询时刻作为时间轴，按此轴应用 fit_ns、eval_ns 和 step。原始每条流仍禁止重复时间戳。summary.json 的 sync 字段包含 query、reused 和 dropped。未配对时刻会被剔除，排查缺测请使用默认模式。max_span_ns 仍独立生效。
- `alignment="sim3"` 在同一批完整拟合帧上求全队共享的正尺度、旋转和平移。使用 alignment.json 的 transforms.sim3，按 R × (scale × p) + t 变换估计位置。姿态只乘旋转。库的 Report.transforms 保留给刚体结果，Sim(3) 参数在 Report.alignment 中。
- `--rotation` 或 `rotation=true` 追加 rotation_deg、rpe_rotation_deg 和对应配准模式的旋转角误差，范围 0–180 度。以每台机器人为单位写入 summary.json、report.md 和逐样本 CSV。无方向或中间缺测时标明原因。机间角度仍单独计算。

## 计算约定

- 估计到参考的刚体拟合按 Kabsch 法，用三阶单边 Jacobi SVD。至多 48 轮，秩阈值为最大奇异值的 1e−10。两组正交基都用叉积补成右手系，检验正交性和行列式。秩小于 2 时不生成旋转。平面非共线可解。逐机和共享用同一批完整帧，每机等权，全程不缩放。
- raw 为平移差的模，dx、dy、dz 为估计减参考。单机和机对保留可用帧。共享和逐机配准的 RMSE 按所有有效位姿的平方差汇总。距离有符号量为估计间距减参考间距，正值表示拉宽。主间距始终使用原始位置。
- 平移 RPE 取两个相对位姿之差的平移范数。分别把两次位置增量用起点旋转的转置变换到各自机体系，二者的差取模。左乘相同刚体变换不改变相对位姿。无姿态时该指标无定义。定义参考 [evo metrics](https://github.com/MichaelGrupp/evo/wiki/Metrics)。
- 四领机边矩阵满足 A Q = P，用 Q 的奇异向量基求解，平移由第一个顶点确定。模板奇异或病态拒算。实际形状降维时继续预测跟随机，条件数记 null，同时对照目标秩和体积比。留出残差只描述相对关系，无法单独给某架飞机归责。
- 实飞的领机使用重建计划，跟随机使用在线目标。报告将两组分开统计。45 对目标间距按领机计划映射原模板生成。四领机留出用原始测量和原始模板。回退时刻留在主报告，unflagged 单独剔除该机被标记的时刻。原始快照时间不代表十架飞机同时更新。
- 所有统计等权。分位数对排序后的 (n−1)p 做线性插值。maximum 是代数最大值，peaks 是绝对值峰值首次和末次出现的时刻，不保证期间连续。

## 输出

| 文件 | 内容 |
|---|---|
| summary.json | 版本、配置、配对率和舍弃行、统计值及分母、峰值、重复计数、逐帧形状、领机缺口、警告 |
| alignment.json | 估计到参考的旋转和平移、拟合时刻和秩。旋转为三行，每行用 x、y、z 表示 |
| samples.csv | t_ns、ID 或机对、指标、值和有效性。source_lines 以竖线分隔，每个 ID 先参考后估计，# 后为从 1 起计的文件行。实飞另有 jsonl_line 和 fallback_id |
| overview.svg | 轨迹或误差曲线、覆盖率、区间和配准方式。缺失处断线，所有数据来自结果对象 |

示例 B 以 20 Hz 生成 400 帧。0–4 秒为正常变换，5–7 秒给 9 号抬高 0.12 m，8–12 秒全队抬高，12–16 秒压平，17–18 秒删除 4 号领机。所有区间左闭右开。

## 机间相对位姿

对配置的机对 A|B，分别计算参考与估计的 R_Aᵀ(p_B − p_A) 和 R_AᵀR_B。relative_position_m 是两向量差的模，relative_rotation_deg 是两相对旋转的最短角差（0 到 180 度）。与跨时刻 RPE 分开统计。默认每个无序机对按 ID 字符串升序取一个方向，显式 pairs 可指定观察者。同侧各机必须在同一世界系，两侧机体系定义一致。缺观察者姿态时位置指标不可用，旋转还需要目标姿态。仅有位置的日志仍可计算间距。两机相距 1 m 时，目标从正前方变为左侧，间距不变而相对位置误差为 √2 m。

## 有界插值

在 eval --config FILE --out DIR 后追加 --interpolate-ns 100000000 可用 100 ms 最大端点间隔替代近邻容差，库调用对应 evaluate 的 interpolate_ns 可选参数。所有流按锚机时刻重采样，精确命中直接保留，位置线性插值，姿态按最短弧 SLERP，端点缺姿态则仅插值位置。不外推，超长间隔留空。端点可复用，max_span_ns 检查重采样后的时刻。summary.json 的 sync.audit 保存非精确点的端点行、权重或排除原因，samples.csv 中以 ~ 连接两端来源。带实飞追溯表的输入不启用此模式。默认仍为单调近邻匹配。

## 多实验覆盖

每个指标独立按原始锚机纳秒时间戳求交集。coverage 是本次有效行数除以本次总行数，common_fraction 是共同帧数除以本次有效行数，零分母记 null。最长连续无效帧仅统计该实验报告内的无效行，窗口外数据不算缺测。common_segments 在各实验时间戳并集上按连续有效行分段，记录首末有效点（含端点），各方都未采样的时间不推断为缺口。区间不代表连续物理时间。

每个指标分别汇总。equal_series 为各可比序列均方误差的算术平均开方，equal_samples 为全部共同样本的平方误差平均开方。每条序列先在所有实验的准确时间戳交集上取样，不要求不同机器人共享全部时刻。无交集序列不计入分母，无可比序列时两项均为 null。JSON 的 series 和 samples 分别给出实际分母。

机对对比取所有实验都记录的同向指标，A|B 不与 B|A 合并。各实验均无有效样本的机对指标不展示。comparison.json 的 rows 保留单机序列，pair_rows 保存机对，rmse 使用 unit 指定的 m 或 deg。兼容字段 rmse_m 对角度始终为空。aggregates 按指标分组，角度值以度计，位置值以米计。报告只检查声明的元数据，仍需使用者确认实验有相同任务和时间原点。

## Studio 单机诊断

空间轨迹的分屏以同一评估时刻展示原始和配准后结果，优先显示对应配置的 Sim(3)、共享或逐机解。两个视图分别按轨迹范围取景，缩放倍率与视角联动，网格仅作视觉辅助。位置着色按逐帧平移误差映射，灰色表示不可用。曲线下方的事件检测仍用原始跟踪误差。

分量表按评估时间轴输出。位置为估计减参考（m），旋转为参考旋转转置乘估计旋转所得矩阵的主旋转向量（°）。旋转向量的模为角度误差，方向为参考机体系中的旋转轴。接近 180° 时可能换向，不能直接将三个分量当作欧拉角。分量图在单机姿态可用时自动计算，导入页的旋转选项控制常规报告的标量角度指标。

尺度曲线使用最近 k 个相邻间隔（k+1 个采样点），计算 100 × (估计累计路程 / 参考累计路程 − 1)。Sim(3) 校正曲线先将估计路程乘全局尺度。k 可选 1、10、20、50、100，按序列长度过滤。时间间隔大于全部评估间隔下中位数的三倍、缺失有效配对、参考累计距离小于 1 mm 或窗口未满时留空。时间兼容模式先移除未配对时刻，窗口按保留下来的时间轴定义。

构建浏览器 WasmGC 后，在安装了 validation/requirements.txt 的环境中运行 `python validation/slam_kitti.py out/suite-cache`。脚本用 NumPy 和 SciPy 独立复算 KITTI 00 ORB 的六轴分量及五种窗口，首次运行需要下载[固定版本的测试文件](benchmark.md)。
