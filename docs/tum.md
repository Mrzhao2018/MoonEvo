# TUM RGB-D 公开轨迹与 evo 对照

实验使用 [evo 固定版本的测试数据](https://github.com/MichaelGrupp/evo/tree/d50976ebc62cbcc8c962b1137ac02fb7e903b914/test/data)。每组包含独立的估计和参考文件，未运行 SLAM 前端。仅下载四个文本文件，按固定摘要校验，原始轨迹不随仓库分发。

从仓库根目录运行，最后一个参数须为新目录。缓存完整时可离线重跑。

~~~powershell
python -m pip install -r validation/requirements.txt
./scripts/check.ps1 -Out out/check-tum
python validation/tum_benchmark.py _build/native/release/build/cmd/moonevo.exe out/tum-cache out/tum-results
~~~

## 固定样本的指标一致性

evo 1.38.0 按 10 ms 容差生成共同样本。脚本核对原始位姿和行序，保留两侧十进制时间戳，将选中的两份 TUM 文件交给 MoonEvo。这样可避开 fr2_desk 原始参考文件的重复时间戳。两边各自进行 SE(3) 刚体配准，不缩放。对照 [evo 平移指标定义](https://github.com/MichaelGrupp/evo/wiki/Metrics)，逐样本核对配准后绝对位置误差和相邻匹配帧的相对平移误差。测试还核对输出时间轴、完整帧数及 RMSE，绝对容差 1e-8 m。

| 估计文件 | 匹配 / 估计 | 覆盖率 | 两工具 APE RMSE | 两工具 RPE RMSE | 逐样本最大绝对差 |
|---|---:|---:|---:|---:|---:|
| fr2_desk_ORB | 2174 / 2893 | 75.15% | 8.119 mm | 3.490 mm | 3.23e-15 m 以内 |
| freiburg1_xyz-rgbdslam | 785 / 788 | 99.62% | 13.470 mm | 5.764 mm | 2.16e-15 m 以内 |

完整数值见[本次对照记录](evo-accuracy.json)的 tum 字段，复现时写入 validation.json。表中差值是本次运行的结果，跨平台末位可能变化。RPE 分别有 2173 和 784 对，匹配帧相邻并不意味着原始采样间隔固定。

该协议验证相同样本上的指标实现，不验证两个工具在未经筛选的输入上能否选出相同样本。两组场景、设备与覆盖率不同，结果不宜用于排列算法优劣。估计和参考使用不同世界坐标系，因此只解读配准后 APE 和相对运动指标，勿把原始位置差当作跟踪异常。
