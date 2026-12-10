%% TEST_COMPONENTS  Isolated Simulink unit tests for GT_v2, DynHX (3-seg 9-ODE), TES, HeatNet
clear; clc;
proj_root = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(proj_root, 'init.m'));

build_lib();
load_system('IEHS_Lib');
P  = device_params();
hn = heatnet_data();

%% 1. Unit Test: GT_v2 step response (800 kW -> 1600 kW -> 1000 kW)
mdl = 'tmp_test_gt2';
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl);
add_block('IEHS_Lib/GT_v2', [mdl '/GT2'], 'Position', [200 60 320 180]);
add_block('simulink/Sources/Step', [mdl '/s1'], 'Position', [40 60 80 90], ...
    'Time', '60', 'Before', '900e3', 'After', '1600e3');
add_block('simulink/Sources/Step', [mdl '/s2'], 'Position', [40 120 80 150], ...
    'Time', '240', 'Before', '0', 'After', '-600e3');
add_block('simulink/Math Operations/Sum', [mdl '/sum'], 'Position', [130 75 150 105]);
add_block('simulink/Sources/Constant', [mdl '/Ta'], 'Position', [40 180 90 205], 'Value', '288.15');
add_block('simulink/Sinks/To Workspace', [mdl '/outP'], 'Position', [390 60 460 85], ...
    'VariableName', 'P_gt', 'SaveFormat', 'Structure With Time');
add_block('simulink/Sinks/To Workspace', [mdl '/outE'], 'Position', [390 110 460 135], ...
    'VariableName', 'exh', 'SaveFormat', 'Structure With Time');
add_block('simulink/Sinks/To Workspace', [mdl '/outD'], 'Position', [390 160 460 185], ...
    'VariableName', 'diag', 'SaveFormat', 'Structure With Time');
add_line(mdl, 's1/1', 'sum/1'); add_line(mdl, 's2/1', 'sum/2');
add_line(mdl, 'sum/1', 'GT2/1'); add_line(mdl, 'Ta/1', 'GT2/2');
add_line(mdl, 'GT2/1', 'outP/1'); add_line(mdl, 'GT2/2', 'outE/1'); add_line(mdl, 'GT2/3', 'outD/1');
set_param(mdl, 'Solver', 'ode15s', 'StopTime', '400', 'MaxStep', '1');
simOut = sim(mdl);
close_system(mdl, 0);

t = simOut.get('P_gt').time;
Pg = simOut.get('P_gt').signals.values / 1e3;
ex = squeeze(simOut.get('exh').signals.values);
if size(ex, 1) == 3 && size(ex, 2) == numel(t), ex = ex.'; end
dg = squeeze(simOut.get('diag').signals.values);
if size(dg, 1) == 6 && size(dg, 2) == numel(t), dg = dg.'; end

idx1 = find(t >= 230, 1); idx2 = numel(t);
fprintf('\n=== [Test 1] GT_v2 Component Dynamic Model ===\n');
fprintf('Full-load (cmd 1600 kW @ t=230s): P_gt=%.1f kW, TIT=%.1f K, T_exh=%.1f C, eta=%.2f%%\n', ...
    Pg(idx1), dg(idx1,2), ex(idx1,2)-273.15, 100*dg(idx1,6));
fprintf('Part-load (cmd 1000 kW @ t=400s): P_gt=%.1f kW, TIT=%.1f K, T_exh=%.1f C, eta=%.2f%%\n', ...
    Pg(idx2), dg(idx2,2), ex(idx2,2)-273.15, 100*dg(idx2,6));
fprintf('Max TIT across entire transient : %.1f K (limit %.1f K)\n', max(dg(:,2)), P.GT.v2.TIT_max);
assert(abs(Pg(idx1) - 1600) < 15, 'GT_v2 failed to track 1600 kW!');
assert(abs(Pg(idx2) - 1000) < 15, 'GT_v2 failed to track 1000 kW!');
assert(max(dg(:,2)) <= P.GT.v2.TIT_max + 25, 'GT_v2 TIT exceeded safe envelope!');

%% 2. Unit Test: DynHX (3-segment 9-ODE counter-flow heat exchanger, Lab 6.2 paradigm)
mdl = 'tmp_test_hx';
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl);
add_block('IEHS_Lib/DynHX', [mdl '/HX'], 'Position', [200 60 330 200]);
% Hot inlet step: 85 C (358.15 K) -> 90 C (363.15 K) at t=100 s; Cold inlet fixed at 50 C (323.15 K)
add_block('simulink/Sources/Step', [mdl '/Th'], 'Position', [40 70 90 100], ...
    'Time', '100', 'Before', '358.15', 'After', '363.15');
add_block('simulink/Sources/Constant', [mdl '/Tc'], 'Position', [40 140 90 170], 'Value', '323.15');
add_block('simulink/Sinks/To Workspace', [mdl '/o1'], 'Position', [400 50 470 75], ...
    'VariableName', 'Tco', 'SaveFormat', 'Structure With Time');
add_block('simulink/Sinks/To Workspace', [mdl '/o2'], 'Position', [400 100 470 125], ...
    'VariableName', 'Tho', 'SaveFormat', 'Structure With Time');
add_block('simulink/Sinks/To Workspace', [mdl '/o3'], 'Position', [400 150 470 175], ...
    'VariableName', 'Qhx', 'SaveFormat', 'Structure With Time');
add_block('simulink/Sinks/To Workspace', [mdl '/o4'], 'Position', [400 200 470 225], ...
    'VariableName', 'Tw',  'SaveFormat', 'Structure With Time');
add_line(mdl, 'Th/1', 'HX/1'); add_line(mdl, 'Tc/1', 'HX/2');
add_line(mdl, 'HX/1', 'o1/1'); add_line(mdl, 'HX/2', 'o2/1');
add_line(mdl, 'HX/3', 'o3/1'); add_line(mdl, 'HX/4', 'o4/1');
set_param(mdl, 'Solver', 'ode15s', 'StopTime', '400', 'MaxStep', '1');
simOut = sim(mdl);
close_system(mdl, 0);

t   = simOut.get('Tco').time;
Tco = simOut.get('Tco').signals.values - 273.15;
Tho = simOut.get('Tho').signals.values - 273.15;
Qhx = simOut.get('Qhx').signals.values / 1e3;
Tw  = squeeze(simOut.get('Tw').signals.values) - 273.15;
if size(Tw, 1) == 3 && size(Tw, 2) == numel(t), Tw = Tw.'; end

% Check steady-state energy balance before step (t=95s) and after step (t=400s)
i1 = find(t >= 95, 1); i2 = numel(t);
Qh1 = P.HX.m_h * P.HX.cp_h * (85.0 - Tho(i1)) / 1e3;
Qc1 = P.HX.m_c * P.HX.cp_c * (Tco(i1) - 50.0) / 1e3;
Qh2 = P.HX.m_h * P.HX.cp_h * (90.0 - Tho(i2)) / 1e3;
Qc2 = P.HX.m_c * P.HX.cp_c * (Tco(i2) - 50.0) / 1e3;

fprintf('\n=== [Test 2] DynHX 3-Segment Counter-Flow Heat Exchanger (9 ODEs) ===\n');
fprintf('Steady @ Th_in=85C, Tc_in=50C: Tc_out=%.2f C, Th_out=%.2f C, Q_cold=%.1f kW, Q_hot=%.1f kW (err=%.3f kW)\n', ...
    Tco(i1), Tho(i1), Qc1, Qh1, abs(Qc1 - Qh1));
fprintf('Steady @ Th_in=90C, Tc_in=50C: Tc_out=%.2f C, Th_out=%.2f C, Q_cold=%.1f kW, Q_hot=%.1f kW (err=%.3f kW)\n', ...
    Tco(i2), Tho(i2), Qc2, Qh2, abs(Qc2 - Qh2));
fprintf('Wall temps [seg1, seg2, seg3] @ t=400s: [%.2f, %.2f, %.2f] C\n', Tw(i2,1), Tw(i2,2), Tw(i2,3));
assert(abs(Qc1 - Qh1) < 1.0 && abs(Qc2 - Qh2) < 1.0, 'DynHX steady-state energy balance failed!');
assert(Tw(i2,1) < Tw(i2,2) && Tw(i2,2) < Tw(i2,3), 'DynHX counter-flow wall gradient wrong!');

%% 3. Unit Test: HeatNet transport delay (step +5 K at H1)
mdl = 'tmp_test_hn';
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl);
add_block('IEHS_Lib/HeatNet', [mdl '/HN'], 'Position', [200 60 340 200]);
add_block('simulink/Sources/Step', [mdl '/Ts'], 'Position', [40 60 90 90], ...
    'Time', '60', 'Before', '343.15', 'After', '348.15');
add_block('simulink/Sources/Constant', [mdl '/Ql'], 'Position', [40 120 110 150], ...
    'Value', '[543.9e3; 869.0e3; 702.5e3]');
add_block('simulink/Sources/Constant', [mdl '/Ta'], 'Position', [40 180 90 210], 'Value', '273.15');
add_block('simulink/Sinks/To Workspace', [mdl '/oTn'], 'Position', [410 70 480 95], ...
    'VariableName', 'Tnode', 'SaveFormat', 'Structure With Time');
add_line(mdl, 'Ts/1', 'HN/1'); add_line(mdl, 'Ql/1', 'HN/2'); add_line(mdl, 'Ta/1', 'HN/3');
add_line(mdl, 'HN/1', 'oTn/1');
set_param(mdl, 'Solver', 'ode15s', 'StopTime', '1800', 'MaxStep', '5');
simOut = sim(mdl);
close_system(mdl, 0);

t  = simOut.get('Tnode').time;
Tn = squeeze(simOut.get('Tnode').signals.values) - 273.15;
if size(Tn, 1) == 6 && size(Tn, 2) == numel(t), Tn = Tn.'; end
% Measure 50%-rise transport delay from t=60 s to H4, H5, H6
d_meas = zeros(1, 3);
for j = 1:3
    y = Tn(:, j + 3);
    y0 = y(find(t >= 55, 1)); yf = y(end);
    idx50 = find(t >= 60 & y >= y0 + 0.5*(yf - y0), 1);
    d_meas(j) = t(idx50) - 60;
end
fprintf('\n=== [Test 3] HeatNet 6-Node Thermal Transport Delay ===\n');
fprintf('50%%-rise delay H4/H5/H6: [%.1f, %.1f, %.1f] s (Ideal L/v: [%.1f, %.1f, %.1f] s)\n', ...
    d_meas(1), d_meas(2), d_meas(3), hn.tau_to_ends(1), hn.tau_to_ends(2), hn.tau_to_ends(3));
assert(d_meas(1) < d_meas(2) && d_meas(2) < d_meas(3), 'Transport delay ordering wrong!');

fprintf('\nALL COMPONENT UNIT TESTS PASSED!\n');
