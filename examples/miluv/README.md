# MILUV 三机定位样本

[MILUV v1](https://doi.org/10.25452/figshare.plus.28386041.v1) 由 Mohammed Shalaby、Syed Shabbir Ahmed、Nicholas Dahdah、Charles Cossette、Jerome Le Ny 和 James R. Forbes 发布。以下派生轨迹和诊断数据沿用 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 许可。锚点坐标来自 [MILUV 开发套件](https://github.com/decargroup/miluv/tree/399ad46f4e6e88c3c98b40aae33fe8e2c6719cff/config/uwb)，保留 [MIT 许可](../../third_party/miluv/LICENSE)。

## 按场加载的实飞案例

[索引](flights/index.json) 描述 15 次双标签三机飞行，包含锚点布局、共同飞行时间范围、候选和有效帧数、两项 RMSE 降幅及文件校验信息。11 场提供配对轨迹与诊断，另外 4 场锚点测距过稀，只提供观测诊断，轨迹项目和降幅均为 `null`。详见[评分方法](../../docs/miluv-suite.md)和[可靠性诊断](../../docs/miluv-reliability.md)。

每个 `.bin` 是独立的 gzip 压缩 UTF-8 JSON，文件名含压缩内容 SHA-256 的前 12 位。解压后包含飞行名、按编号排序的六个锚点、双实验项目、逐机观测和署名。项目共用一份动捕参考，保留原始 CSV 精度。只在三机共同有效的时刻提供三维位置。

`rows` 保留所有候选时刻，先按时间再按机号排序。每行依次为秒、机号（1–3）、锚点测距条数、首末测距相对时刻（两列，毫秒）、水平几何强度、去偏测高峰值（米）、[标记位](../../validation/miluv_reliability.py)、独立和协同的位置误差（两列，米）。缺失值用 `null` 表示。标记含 `NO_SOLUTION`、`TEAM_HEIGHT` 或 `NO_TRUTH` 的时刻不计入评分。

按[诊断复现步骤](../../docs/miluv-reliability.md#复现)生成本地结果后，在仓库根目录核对校验值、时间轴、位置、标记与观测数值。

```sh
python validation/miluv_bundle.py out/miluv-reliability
```

可追加 `--flight default_3_random_0` 检查单场。位置和误差容差为 1e−5 m，几何强度容差为 1e−5，降幅容差为 0.02 个百分点。更新全部资源时追加 `--write`，仅分发索引中列出的文件。

## 内嵌的 28 秒样本

[sample.json](sample.json) 取 `default_3_random_0` 的 16.0 至 43.9 秒，将三机动捕位置重采样到 10 Hz，用 UWB 和测高数据离线计算独立定位及协同定位轨迹。三组轨迹各包含 280 帧、840 个三维位置。样本保留每次实验的设置和来源说明，两个实验共用一份动捕参考。Studio 加载时将顶层 `reference` 还原到两组 `request.reference`。

按[基准文档](../../docs/miluv.md)生成 `out/miluv-uwb` 后，在仓库根目录运行以下命令。脚本逐行核对时间戳、成员、三维位置及项目配置，位置允许 1e−5 m 的跨平台数值差异。

```sh
python validation/miluv_sample.py out/miluv-uwb
```

更新样本时追加 `--write`。脚本从 `miluv.moonevo.json` 复制完整精度的轨迹，省去一份重复的参考轨迹。原始传感器日志不随样本分发。
