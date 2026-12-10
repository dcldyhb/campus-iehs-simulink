function P = device_params()
%DEVICE_PARAMS  Unified, traceable equipment parameters for MW-scale Campus IEHS.
%   Derived from:
%     - IEEE 33-bus electrical load: 2044.6 .. 3695.0 kW (nominal 3715 kW)
%     - BDG2 Crow (2016-03-18) scaled thermal load: 1288.8 .. 2058.0 kW (HPR = 0.5570)
%     - NASA POWER solar irradiance (Crow 45.388N, 75.696W): peak 750.35 W/m^2

hn = heatnet_data();

%% 1. Recuperated Gas Turbine (1.6 MW modular array, Capstone C200/C1000S archetype)
%  Covers 100% of night/base heating (~1.29 MW) and ~85% of peak heating (~2.06 MW).
P.GT.P_rated = 1600e3;      % Rated electrical output [W]
P.GT.P_min   = 320e3;       % Minimum stable load (20% rated) [W]
P.GT.P0      = 1100e3;      % Initial electrical output [W]

% --- v1: Characteristic first-order model (for modeling-fidelity comparison) ---
P.GT.v1.tau    = 6.0;       % Electrical power response time constant [s]
P.GT.v1.ramp   = 120e3;     % Ramp rate limit [W/s]
P.GT.v1.eta0   = 0.19;      % No-load efficiency intercept [-]
P.GT.v1.k_eta  = 0.155;     % Load-dependent efficiency slope (full load eta = 34.5%)
P.GT.v1.LHV    = 50e6;      % Natural gas LHV [J/kg] (GB/T 11062)
P.GT.v1.m_air  = 9.90;      % Rated air mass flow [kg/s]
P.GT.v1.T_exh0 = 562.6;     % Rated exhaust temp after recuperator [K] (289.5 C)
P.GT.v1.dT_exh = 35.0;      % Exhaust temp drop at zero load [K]

% --- v2: Component-level physical dynamic model (Compressor + Recuperator + Combustor + Turbine) ---
% Thermodynamically calibrated at ISO design point (T1=288.15 K, p1=101325 Pa, pi_c=5.0, TIT=1250 K):
%   T2 = 503.85 K, Pc = 2146.0 kW, T4 = 923.5 K, T_rec = 864.75 K, T_exh = 562.6 K (289.5 C)
%   m_f0 = 0.0913 kg/s, m_t0 = 9.9913 kg/s, Pt = 3751.3 kW, P_gt = 1605.3 kW, eta_el = 35.16%
P.GT.v2.p1       = 101325;  % Ambient pressure [Pa]
P.GT.v2.T1_ref   = 288.15;  % ISO reference inlet temp [K] (15 C)
P.GT.v2.pi_ref   = 5.0;     % Design compressor pressure ratio [-]
P.GT.v2.m_ref    = 9.90;    % Design compressor air mass flow [kg/s]
P.GT.v2.eta_c    = 0.78;    % Compressor isentropic efficiency [-]
P.GT.v2.cp_a     = 1005;    % Air specific heat [J/(kg*K)]
P.GT.v2.ga_exp   = 0.2857;  % (gamma_a - 1)/gamma_a for air (gamma_a = 1.40)

P.GT.v2.eps_rec  = 0.86;    % Recuperator effectiveness [-]
P.GT.v2.tau_rec  = 8.0;     % Recuperator metal wall thermal lag [s]

P.GT.v2.dp_comb  = 0.04;    % Combustor fractional pressure drop [-]
P.GT.v2.V_comb   = 0.65;    % Combustor plenum volume [m^3]
P.GT.v2.R_g      = 287.0;   % Gas constant [J/(kg*K)]
P.GT.v2.LHV      = 50e6;    % Natural gas LHV [J/kg]
P.GT.v2.eta_b    = 0.98;    % Combustion efficiency [-]
P.GT.v2.cp_g     = 1150;    % Flue gas specific heat [J/(kg*K)]
P.GT.v2.TIT_des  = 1250.0;  % Design turbine inlet temperature [K]
P.GT.v2.TIT_max  = 1280.0;  % Hard TIT protection limit [K] (strictly near design 1250 K!)

P.GT.v2.eta_t    = 0.805;   % Turbine isentropic efficiency [-]
P.GT.v2.gg_exp   = 0.2500;  % (gamma_g - 1)/gamma_g for hot flue gas (gamma_g = 1.333)
% Exact Stodola choke constant calibrated at design point:
p3_des = P.GT.v2.pi_ref * P.GT.v2.p1 * (1 - P.GT.v2.dp_comb); % 486,360 Pa
T2_des = P.GT.v2.T1_ref * (1 + (P.GT.v2.pi_ref^P.GT.v2.ga_exp - 1) / P.GT.v2.eta_c);
T4_des = P.GT.v2.TIT_des * (1 - P.GT.v2.eta_t * (1 - (p3_des / P.GT.v2.p1)^(-P.GT.v2.gg_exp)));
Trec_des = T2_des + P.GT.v2.eps_rec * (T4_des - T2_des);
mf_des = P.GT.v2.m_ref * P.GT.v2.cp_g * (P.GT.v2.TIT_des - Trec_des) / ...
         (P.GT.v2.LHV * P.GT.v2.eta_b - P.GT.v2.cp_g * P.GT.v2.TIT_des);
mt_des = P.GT.v2.m_ref + mf_des;
P.GT.v2.k_t      = mt_des * sqrt(P.GT.v2.TIT_des) / ...
                   (p3_des * sqrt(1 - (P.GT.v2.p1 / p3_des)^2));
P.GT.v2.p3_0     = p3_des * 0.86; % Initial combustor pressure near ~1.1 MW
P.GT.v2.T4_0     = T4_des * 0.96; % Initial recuperator wall temperature [K]
P.GT.v2.mf_des   = mf_des;        % ~0.0913 kg/s
P.GT.v2.mf_0     = mf_des * 0.72; % Initial fuel flow [kg/s]
P.GT.v2.mf_max   = mf_des * 1.15; % Max fuel valve capacity [kg/s]
P.GT.v2.tau_f    = 0.4;           % Fuel actuator lag [s]
P.GT.v2.tau_sh   = 2.0;           % Shaft / generator electromechanical lag [s]
P.GT.v2.Kp_gov   = 3.5e-8;        % Governor proportional gain [(kg/s)/W]
P.GT.v2.Ki_gov   = 1.2e-8;        % Governor integral gain [(kg/s)/(W*s)]

%% 2. Distributed PV Arrays (1.2 MWp total = 600 kWp @ Bus 14 + 600 kWp @ Bus 30)
%  ~32.5% of IEEE 33 peak load; peak daytime output ~920 kW at G=750 W/m^2.
P.PV.P_stc_1 = 600e3;       % PV1 rated STC power @ Bus 14 [W]
P.PV.P_stc_2 = 600e3;       % PV2 rated STC power @ Bus 30 [W]
P.PV.P_stc   = 1200e3;      % Total PV rated power [W]
P.PV.gamma   = -0.0035;     % Power temp coefficient [1/K] (LONGi Hi-MO 5 spec)
P.PV.k_NOCT  = 0.03;        % Cell temp rise coefficient [K/(W/m^2)]

%% 3. Battery Energy Storage System (600 kW / 1200 kWh LFP @ Bus 18)
%  Power covers 50% of total PV rated capacity (full cloud-dip compensation); 2 h energy buffer.
P.BAT.P_max   = 600e3;      % Max charge/discharge power [W]
P.BAT.E_kWh   = 1200;       % Energy capacity [kWh]
P.BAT.eta_ch  = 0.95;       % Charging efficiency [-]
P.BAT.eta_dis = 0.95;       % Discharging efficiency [-]
P.BAT.tau     = 1.0;        % PCS inverter response time constant [s]
P.BAT.SOC0    = 0.50;       % Initial state of charge [-]
P.BAT.SOC_min = 0.15;       % Minimum SOC limit [-]
P.BAT.SOC_max = 0.90;       % Maximum SOC limit [-]

%% 4. Electric Boiler (1.0 MW @ Bus 6 / Primary Heat Hub)
%  Covers (Q_peak 2.06 MW - GT waste heat) with >25% regulation margin.
P.EB.P_rated = 1000e3;      % Rated electrical input [W]
P.EB.eta     = 0.98;        % Electro-thermal efficiency [-]
P.EB.tau     = 30.0;        % Thermal inertia time constant [s]
P.EB.ramp    = 100e3;       % Ramp rate limit [W/s]
P.EB.P0      = 250e3;       % Initial electrical power [W]

%% 5. Flue-Gas-to-Primary-Water Waste Heat Recovery Unit (WHRec)
P.WHR.eps     = 0.78;       % Flue-gas heat recovery effectiveness [-]
P.WHR.cp_exh  = 1150;       % Flue gas specific heat [J/(kg*K)]
P.WHR.T_exh_min = 353.15;   % Minimum exhaust stack temp [K] (80 C dew-point protection)
P.WHR.T_pri_max = 368.15;   % Max primary water outlet temp [K] (95 C)
P.WHR.m_pri   = 25.0;       % Primary loop mass flow rate [kg/s]
P.WHR.Q_max   = 2200e3;     % Max thermal recovery rating [W]
P.WHR.tau     = 15.0;       % Gas-side/water-side thermal lag [s]

%% 6. Central Dynamic Counter-Flow Heat Exchanger (DynHX: Primary Loop <-> Secondary HeatNet)
%  Directly extends Course Lab 6.2 (3-segment Hot Fluid - Metal Wall - Cold Fluid, 9 ODEs):
%    W_c * dT_c/dt = m_c * cp * (T_c_in - T_c) - h_c * A_seg * (T_c - T_w)
%    W_h * dT_h/dt = m_h * cp * (T_h_in - T_h) - h_h * A_seg * (T_h - T_w)
%    W_w * dT_w/dt = h_c * A_seg * (T_c - T_w) + h_h * A_seg * (T_h - T_w)
%  Sized via LMTD for Q_des = 2058 kW: Primary 85->65 C, Secondary 50->70 C (LMTD ~15 K).
P.HX.N_seg   = 3;           % 3 counter-flow segments (9 coupled ODE states)
P.HX.m_c     = hn.m_dot(1); % Secondary (cold) loop flow rate [kg/s] = 25.268 kg/s
P.HX.m_h     = 25.0;        % Primary (hot) loop flow rate [kg/s]
P.HX.cp_c    = 4186;        % Cold water specific heat [J/(kg*K)]
P.HX.cp_h    = 4186;        % Hot water specific heat [J/(kg*K)]
P.HX.h_c     = 6000;        % Cold-side convective HTC [W/(m^2*K)] (plate HX)
P.HX.h_h     = 6000;        % Hot-side convective HTC [W/(m^2*K)] (plate HX)
P.HX.A_tot   = 48.0;        % Total heat transfer area [m^2] (U*A = 144 kW/K)
P.HX.A_seg   = P.HX.A_tot / P.HX.N_seg; % 16.0 m^2 per segment
P.HX.mc_seg  = 60.0;        % Cold water holdup mass per segment [kg]
P.HX.mh_seg  = 60.0;        % Hot water holdup mass per segment [kg]
P.HX.Ww_seg  = 90e3;        % Metal wall heat capacity per segment [J/K] (180 kg steel * 500)
% Initial segment temperatures (counter-flow linear profile: cold 50->70 C, hot 85->65 C)
P.HX.Tc_init = [329.8, 336.5, 343.15];  % [K] segments 1,2,3 (outlet = Tc(3) = 70 C)
P.HX.Th_init = [344.8, 351.5, 358.15];  % [K] segments 1,2,3 (outlet = Th(1) = 71.7 C)
P.HX.Tw_init = [337.3, 344.0, 350.65];  % [K] wall segments 1,2,3

%% 7. 5-Node Stratified Thermal Energy Storage Tank (TES, Primary Loop Side)
%  60 m^3 total volume (12 m^3/layer); 30 K operating swing -> ~2093 kWh thermal buffer.
P.TES.V_node = 12.0;        % Volume per layer [m^3] (5 layers = 60 m^3)
P.TES.UA     = 5.0;         % Heat loss coefficient per layer [W/K]
P.TES.T_min  = 323.15;      % Min tank temp [K] (50 C)
P.TES.T_max  = 363.15;      % Max tank temp [K] (90 C)
P.TES.cp_w   = 4186;        % Water specific heat [J/(kg*K)]
P.TES.rho_w  = 1000;        % Water density [kg/m^3]
P.TES.Q_max  = 500e3;       % Max charge/discharge thermal power [W]
P.TES.T_init = [353.15, 348.15, 343.15, 338.15, 333.15]; % Initial stratified profile (80..60 C)

%% 8. Multi-Mode EMS Parameters
%  Modes: 1 = FTL (Following Thermal Load), 2 = FEL (Following Electric Load), 3 = Coordinated
P.EMS.mode        = 3;      % Default: Coordinated multi-timescale EMS
P.EMS.T_sec_set   = 343.15; % Secondary supply temp setpoint [K] (70 C)
P.EMS.k_hpr_gt    = 1.15;   % Nominal GT waste-heat-to-electric ratio [-]
P.EMS.tau_lpf_gt  = 180.0;  % Slow LPF time constant for GT dispatch [s]
P.EMS.tau_hpf_bat = 60.0;   % High-pass cutoff for battery fast compensation [s]
P.EMS.Kp_eb       = 180e3;  % EB secondary temperature feedback gain [W/K]
P.EMS.deadband_T  = 0.3;    % EB temperature deadband [K]
P.EMS.tes_band_T  = 1.5;    % TES charge/discharge trigger band around T_sec_set [K]
P.EMS.enable_bat  = 1;      % Toggle for ablation experiments
P.EMS.enable_tes  = 1;      % Toggle for ablation experiments
P.EMS.enable_hn_inertia = 1;% Toggle for HeatNet thermal inertia ablation

%% 9. Environmental & Carbon Evaluation Factors
P.ENV.EF_grid = 0.5703;     % Grid CO2 emission factor [kgCO2/kWh] (MEE China 2022)
P.ENV.EF_gas  = 0.2016;     % Natural gas CO2 factor [kgCO2/kWh_th] (~2.75 kgCO2/kg CH4)
end
