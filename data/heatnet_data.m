function hn = heatnet_data()
%HEATNET_DATA  6-node / 5-pipe secondary campus district heating network (70/50 C).
%   Topology (tree):
%     H1 (Central Heat Exchange Station outlet)
%      |-- Pipe 1 (H1->H2) --> H2
%                               |-- Pipe 3 (H2->H4) --> H4 (Zone 1: Keisha, 543.9 kW)
%                               |-- Pipe 2 (H2->H3) --> H3
%                                                        |-- Pipe 4 (H3->H5) --> H5 (Zone 2: Omer,    869.0 kW)
%                                                        |-- Pipe 5 (H3->H6) --> H6 (Zone 3: Winston, 702.5 kW)
%
%   Design mass flows strictly derived from Crow 2016-03-18 scaled peak thermal loads
%   at CJJ 34 low-temperature heating deltaT = 20 K (70 C supply / 50 C return).

hn.rho_w = 1000;      % Water density [kg/m^3]
hn.cp_w  = 4186;      % Water specific heat [J/(kg*K)]

hn.T_sup_des = 343.15; % Design secondary supply temperature [K] (70 C)
hn.T_ret_des = 323.15; % Design secondary return temperature [K] (50 C)
hn.dT_des    = hn.T_sup_des - hn.T_ret_des; % 20 K

% Terminal design peak thermal loads [W] strictly from typical_day_24h_meta.json
hn.Q_des_W = [543.9e3; 869.0e3; 702.5e3];  % [H4; H5; H6], sum of peaks = 2115.4 kW

% Mass flow rates [kg/s] from m = Q / (cp * dT_des)
m3 = hn.Q_des_W(1) / (hn.cp_w * hn.dT_des); % Pipe 3 (H2->H4):  6.497 kg/s
m4 = hn.Q_des_W(2) / (hn.cp_w * hn.dT_des); % Pipe 4 (H3->H5): 10.380 kg/s
m5 = hn.Q_des_W(3) / (hn.cp_w * hn.dT_des); % Pipe 5 (H3->H6):  8.391 kg/s
m2 = m4 + m5;                                % Pipe 2 (H2->H3): 18.771 kg/s
m1 = m2 + m3;                                % Pipe 1 (H1->H2): 25.268 kg/s

hn.fnode = [1; 2; 2; 3; 3];
hn.tnode = [2; 3; 4; 5; 6];
hn.m_dot = [m1; m2; m3; m4; m5];             % [kg/s]

% Campus pipe lengths [m] and standard DN inner diameters [m] (velocities 0.68..1.06 m/s)
% DN200, DN150, DN100, DN125, DN125
hn.L_pipe = [160; 140; 180; 150; 200];       % [m]
hn.D_pipe = [0.200; 0.150; 0.100; 0.125; 0.125]; % [m]

% Pre-insulated buried pipe linear heat loss coefficient [W/(m*K)] (CJJ 34 typical)
hn.k_loss = 0.80;                            % [W/(m*K)]

% Spatial discretization segments per pipe (6 segments * 5 pipes = 30 ODE states)
hn.N_seg  = 6;
hn.T_init = hn.T_sup_des;                    % Initial pipe temperature [K]

% Derived velocities [m/s] & ideal transport delays [s] (for reporting & verification)
A_pipe = pi * hn.D_pipe.^2 / 4;
hn.vel_ms   = hn.m_dot ./ (hn.rho_w * A_pipe);
hn.tau_pipe = hn.L_pipe ./ hn.vel_ms;
hn.tau_to_ends = [
    hn.tau_pipe(1) + hn.tau_pipe(3);                 % H1 -> H4 (~417 s)
    hn.tau_pipe(1) + hn.tau_pipe(2) + hn.tau_pipe(4);% H1 -> H5 (~509 s)
    hn.tau_pipe(1) + hn.tau_pipe(2) + hn.tau_pipe(5);% H1 -> H6 (~626 s)
];
end
