# MILUV 三机定位样本

[MILUV v1](https://doi.org/10.25452/figshare.plus.28386041.v1) 由 Mohammed Shalaby、Syed Shabbir Ahmed、Nicholas Dahdah、Charles Cossette、Jerome Le Ny 和 James R. Forbes 发布。[sample.json](sample.json) 中的派生轨迹沿用 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 许可。

MoonEvo 取 `default_3_random_0` 的 16.0 至 43.9 秒，将三机动捕位置重采样到 10 Hz，用 UWB 和测高数据离线计算独立定位及协同定位轨迹。三组轨迹各包含 280 帧、840 个三维位置。样本保留每次实验的设置和来源说明，两个实验共用一份动捕参考。Studio 加载时将顶层 `reference` 还原到两组 `request.reference`。

按[基准文档](../../docs/miluv.md)生成 `out/miluv-uwb` 后，在仓库根目录运行以下命令。脚本逐行核对时间戳、成员、三维位置及项目配置，位置允许 1e−5 m 的跨平台数值差异。

```sh
python validation/miluv_sample.py out/miluv-uwb
```

更新样本时追加 `--write`。脚本从 `miluv.moonevo.json` 复制完整精度的轨迹，省去一份重复的参考轨迹。原始传感器日志不随样本分发。
