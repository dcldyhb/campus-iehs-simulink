# 校园电-热综合能源系统动态建模与仿真（IEHS）

> 对应《能源系统仿真实验》大作业题目一：**基于回热式燃气轮机、动态板式换热器与分层储热的校园电-热综合能源系统多时间尺度动态建模及协调控制研究**（IEEE 33 节点配电网 + 6 节点校园供热管网）。

---

## 1. 工程目录结构

```text
project/
├── init.m                              % 一键初始化 MATLAB 搜索路径
├── data/
│   ├── case33bw.m                      % MATPOWER 官方 IEEE 33 原始参考文件
│   ├── ieee33_data.m                   % IEEE 33 标准化数据函数（不依赖 MATPOWER）
│   ├── heatnet_data.m                  % 6 节点/5 管段二次供热网参数（由实测峰值反算）
│   ├── device_params.m                 % 全套 MW 级设备机理与控制参数（含来源说明）
│   ├── typical_day_24h.csv / .mat      % BDG2 Crow (2016-03-18) + NASA POWER 24h 实测数据
│   ├── typical_day_24h_meta.json       % 典型日统计与缩放元信息（HPR = 0.5570）
│   └── raw/                            % BDG2 & NASA POWER 原始数据归档
├── functions/
│   └── pf33_bfs.m                      % IEEE 33 前推回代法（BFS）交流潮流求解器
├── lib/
│   └── IEHS_Lib.slx                    % 10 个带掩码的严格真因果 Simulink 库元件
├── models/
│   ├── IEHS_Main.slx                   % 顶层整机模型（含部件级 GT_v2 + 3段动态换热器 DynHX）
│   └── IEHS_v1.slx                     % 对照整机模型（特性级 GT_v1，用于建模精度对比）
├── scripts/
│   ├── screen_bdg2_sites.py            % BDG2 站点与楼宇初筛脚本
│   ├── inspect_typical_days.py         % 候选站点热表精度与典型日体检脚本
│   ├── build_typical_day.py            % Crow 2016-03-18 + NASA POWER 数据打包脚本
│   ├── build_lib.m                     % 脚本化生成 lib/IEHS_Lib.slx
│   ├── build_model.m                   % 脚本化搭建顶层 IEHS_Main.slx / IEHS_v1.slx
│   └── run_experiments.m               % 一键运行全套 11 组实验、导出指标表与 9 张 300 DPI 图
├── tests/
│   ├── test_pf33.m                     % IEEE 33 潮流基准校验（对标 Baran & Wu 1989）
│   ├── test_components.m               % GT_v2 / DynHX / HeatNet 独立部件单元测试
│   └── test_steady_state.m             % Exp 0 整机稳态能量守恒校验
└── results/
    ├── summary_metrics.csv             % 24h 多策略与消融定量评价指标汇总表
    ├── all_experiments.mat             % 全部 11 组工况完整仿真波形数据
    └── figures/                        % 9 张 300 DPI 论文级实验图（fig01 ~ fig09）
```

---

## 2. 核心系统配置与数据溯源

| 子系统/设备 | 额定参数 | 推导与数据来源 |
|---|---|---|
| **电力网络（PF33）** | 12.66 kV，33 节点 / 32 运行支路，基准负荷 3715 kW + j 2300 kVar | MATPOWER `case33bw.m`（Baran & Wu 1989），前推回代交流潮流；无 DG 校验 $V_{\min}=0.913090\ \text{pu}$、网损 $202.6771\ \text{kW}$ |
| **24 h 源-荷数据** | 电 `2044.6~3695.0 kW`，热 `1288.8~2058.0 kW`，`HPR=0.5570`；$G_{\max}=750.35\ \text{W/m}^2$，$T_{\text{amb}}=-3.9\sim 2.7\ ^\circ\text{C}$ | BDG2 `Crow` 校园 3 栋楼（`Keisha`/`Omer`/`Winston`）`2016-03-18` 实测电/热表与气温 + NASA POWER 同坐标同日 `ALLSKY_SFC_SW_DWN` |
| **回热式燃机（GT_v2）** | 1.6 MW（节点 E6），6 状态部件级动态模型（压气机+回热器壁面滞后+燃烧室容积+透平 Stodola+交叉限幅调速器） | 对标 Capstone C200/C1000S 模块化集群；满载效率 34.8%–35.2%，排烟 ~289 °C，瞬态 $\text{TIT}\le 1280\ \text{K}$ |
| **余热回收器（WHRec）** | $\varepsilon=0.78$，排烟露点下限 80 °C，一次侧最大 2.2 MW，动态滞后 15 s | 烟气-一次水动态余热回收模型 |
| **中央动态换热器（DynHX）** | **3 段逆流 9 阶耦合 ODE**（冷流体+金属壁面+热流体），$A=48\ \text{m}^2$，$U A=144\ \text{kW/K}$ | **直接继承拓展课程实验 6.2（`ColdSteam / HotSteam / Wall`）建模方法**，连接一次高温网（85/65 °C）与二次校园管网（70/50 °C） |
| **分层储热水箱（TES）** | 60 m³（5 层 × 12 m³），50–90 °C，±500 kW | 5 节点定向平流 + 层间导热 + 环境散热模型 |
| **6 节点供热管网（HeatNet）** | 5 管段（DN100–DN200，140–200 m），总流量 25.27 kg/s（流速 0.68–1.06 m/s） | 按 CJJ 34 与 Crow 三楼实测峰值（543.9 / 869.0 / 702.5 kW）反算，30 阶迎风空间离散，末端传输延迟 417 / 508 / 623 s |
| **分布式光伏（PV1/PV2）** | 1.2 MWp（600 kWp @ E14 + 600 kWp @ E30），$\gamma=-0.35\%/\text{K}$ | 隆基 Hi-MO 5 单晶组件典型温度系数 |
| **电锅炉（EB）与电池（Batt）** | EB：1.0 MW @ E6（$\eta=0.98,\ \tau=30\ \text{s}$）；Batt：600 kW / 1200 kWh @ E18（$\eta=0.95,\ \tau=1\ \text{s}$） | 覆盖热负荷峰值缺额与 50% PV 瞬时云遮补偿，电池位于最弱末端节点 E18 支撑电压 |

---

## 3. 一键复现命令（MATLAB R2026a）

```matlab
cd('/Users/fangyan/Documents/大学资料/大三上/能源系统仿真实验/作业/大作业/project')
init
test_pf33          % 校验 IEEE 33 潮流精度（0.913090 pu, 202.6771 kW）
test_components    % 校验 GT_v2、DynHX（3段9ODE）、HeatNet 独立部件特性
test_steady_state  % 校验 Exp 0 整机稳态电/热能量守恒（电误差 0.0000%）
run_experiments    % 批量运行全部 11 组实验，导出 summary_metrics.csv 与 9 张图
```

查看 Simulink 可视化框图：
```matlab
open_system('IEHS_Lib')    % 查看 10 个掩码元件库
open_system('IEHS_Main')   % 查看顶层五子系统与 DynHX 耦合结构
```

---

## 4. 24 小时典型日定量对照结果（`results/summary_metrics.csv`）

| 实验工况 | 购电峰值 (kW) | 日网损 (kWh) | 最低电压 (pu) | 二次供水均温 (°C) | 供水温度 RMSE (°C) | GT 平均效率 (%) | 日耗气量 (t) | 综合能效 (%) | 日碳排 (tCO₂) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Exp4a_FTL（以热定电）** | 1661.9 | 1386.9 | 0.9547 | 69.57 | 0.44 | 34.84 | 7.36 | 78.8 | 37.73 |
| **Exp4b_FEL（以电定热）** | 1563.7 | 1376.4 | 0.9531 | 71.56 | 4.30 | 35.25 | 7.84 | 76.9 | 37.22 |
| **Exp4c_Coordinated（电-热协调）** | **1472.8** | **1375.6** | **0.9531** | **69.57** | **0.44** | **35.01** | **7.55** | **78.2** | **37.38** |
| **Exp5b_NoStorage（无电/热储）** | 1565.4 | 1380.6 | 0.9546 | 72.55 | 5.37 | 35.25 | 7.84 | 76.7 | 37.42 |
| **Exp5b_BatOnly（仅电储无热储）** | 1490.6 | 1379.5 | 0.9532 | 72.55 | 5.37 | 35.25 | 7.84 | 76.6 | 37.50 |
