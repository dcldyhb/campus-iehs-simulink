%% RUN_EXPERIMENTS  Run full IEHS experimental suite (Exp 0 - Exp 5), compute metrics, and generate figures
clear; clc; close all;
proj_root = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(proj_root, 'init.m'));

fig_dir = fullfile(proj_root, 'results', 'figures');
if ~exist(fig_dir, 'dir'), mkdir(fig_dir); end

% Ensure both models are built & loaded
if ~isfile(fullfile(proj_root, 'models', 'IEHS_Main.slx'))
    build_model('GT_v2', 'IEHS_Main');
end
if ~isfile(fullfile(proj_root, 'models', 'IEHS_v1.slx'))
    build_model('GT_v1', 'IEHS_v1');
end

P   = device_params();
net = ieee33_data();
dat = load(fullfile(proj_root, 'data', 'typical_day_24h.mat'));

fprintf('=========================================================================\n');
fprintf('  Running Complete Campus IEHS Simulation Suite (IEEE 33 + DynHX + 6-HN)\n');
fprintf('=========================================================================\n');

%% Run all scenarios via unified helper
R = struct();
R.exp1_cloud   = run_case('IEHS_Main', 1, 3, 1, 1, 1, 7200,  10, 'Exp 1: PV Cloud Dip (300 s)');
R.exp2a_estep  = run_case('IEHS_Main', 2, 3, 1, 1, 1, 7200,  10, 'Exp 2a: Electric Load Step (+460 kW)');
R.exp2b_hstep  = run_case('IEHS_Main', 3, 3, 1, 1, 1, 7200,  10, 'Exp 2b: Thermal Load Step (+300 kW)');
R.exp5a_noiner = run_case('IEHS_Main', 3, 3, 1, 1, 0, 7200,  10, 'Exp 5a: Thermal Step (No Pipe Inertia)');

R.exp4a_ftl    = run_case('IEHS_Main', 4, 1, 1, 1, 1, 86400, 30, 'Exp 4a: 24h FTL (Following Thermal)');
R.exp4b_fel    = run_case('IEHS_Main', 4, 2, 1, 1, 1, 86400, 30, 'Exp 4b: 24h FEL (Following Electric)');
R.exp4c_coord  = run_case('IEHS_Main', 4, 3, 1, 1, 1, 86400, 30, 'Exp 3/4c: 24h Coordinated EMS');

R.exp5b_nostor = run_case('IEHS_Main', 4, 3, 0, 0, 1, 86400, 30, 'Exp 5b-1: 24h No Battery / No TES');
R.exp5b_batonl = run_case('IEHS_Main', 4, 3, 1, 0, 1, 86400, 30, 'Exp 5b-2: 24h Battery Only (No TES)');

R.exp5c_gt1    = run_case('IEHS_v1',   5, 3, 1, 1, 1, 7200,  10, 'Exp 5c-1: GT_v1 Characteristic Model');
R.exp5c_gt2    = run_case('IEHS_Main', 5, 3, 1, 1, 1, 7200,  10, 'Exp 5c-2: GT_v2 Component Model');

%% Compute & Save Quantitative Metrics Table
cases_24h = { ...
    'Exp4a_FTL',         R.exp4a_ftl; ...
    'Exp4b_FEL',         R.exp4b_fel; ...
    'Exp4c_Coordinated', R.exp4c_coord; ...
    'Exp5b_NoStorage',   R.exp5b_nostor; ...
    'Exp5b_BatOnly',     R.exp5b_batonl};

rows = {};
fprintf('\n=== 24-Hour Quantitative Performance Comparison (Crow 2016-03-18) ===\n');
fprintf('%-18s | %7s | %6s | %6s | %6s | %6s | %6s | %6s | %6s | %6s\n', ...
    'Case', 'Psl_pk', 'Ploss', 'Vmin', 'Tsec', 'T_rmse', 'GT_eta', 'Fuel_t', 'SysEff', 'CO2_t');
fprintf('%s\n', repmat('-', 1, 102));

for k = 1:size(cases_24h, 1)
    nm = cases_24h{k, 1};
    s  = cases_24h{k, 2};
    m  = compute_metrics(s, P);
    fprintf('%-18s | %7.1f | %6.1f | %6.4f | %6.2f | %6.2f | %5.2f%% | %6.2f | %5.1f%% | %6.2f\n', ...
        nm, m.P_slack_peak_kW, m.E_loss_kWh, m.V_min_pu, m.T_sec_mean_C, ...
        m.T_sec_rmse_K, m.GT_eta_pct, m.Fuel_ton, m.Sys_eff_pct, m.CO2_ton);
    rows(k, :) = {nm, m.P_slack_peak_kW, m.P_slack_std_kW, m.E_grid_MWh, m.E_loss_kWh, ...
        m.V_min_pu, m.V_max_pu, m.T_sec_mean_C, m.T_sec_rmse_K, m.Q_rec_MWh, m.Q_eb_MWh, ...
        m.Q_del_MWh, m.Q_unmet_kWh, m.GT_eta_pct, m.Fuel_ton, m.Sys_eff_pct, m.CO2_ton}; %#ok<SAGROW>
end

T_metrics = cell2table(rows, 'VariableNames', { ...
    'Case','P_slack_peak_kW','P_slack_std_kW','E_grid_MWh','E_loss_kWh', ...
    'V_min_pu','V_max_pu','T_sec_mean_C','T_sec_rmse_K','Q_rec_MWh','Q_eb_MWh', ...
    'Q_del_MWh','Q_unmet_kWh','GT_eta_pct','Fuel_ton','Sys_eff_pct','CO2_ton'});
writetable(T_metrics, fullfile(proj_root, 'results', 'summary_metrics.csv'));
save(fullfile(proj_root, 'results', 'all_experiments.mat'), 'R', 'T_metrics', '-v7.3');

%% Generate Publication-Quality Figures (300 DPI)
set(0, 'DefaultAxesFontSize', 10, 'DefaultLineLineWidth', 1.5);
plot_fig01_inputs(dat, fig_dir);
plot_fig02_cloud(R.exp1_cloud, fig_dir);
plot_fig03_steps(R.exp2a_estep, R.exp2b_hstep, fig_dir);
plot_fig04_dynhx(R.exp2b_hstep, fig_dir);
plot_fig05_24h_coord(R.exp4c_coord, fig_dir);
plot_fig06_ieee33_voltage(R.exp4c_coord, net, dat, fig_dir);
plot_fig07_strategies(R.exp4a_ftl, R.exp4b_fel, R.exp4c_coord, T_metrics, fig_dir);
plot_fig08_ablations(R.exp2b_hstep, R.exp5a_noiner, R.exp5b_nostor, R.exp5b_batonl, R.exp4c_coord, fig_dir);
plot_fig09_gt_fidelity(R.exp5c_gt1, R.exp5c_gt2, fig_dir);

fprintf('\nALL EXPERIMENTS, METRICS CSV, AND 9 FIGURES COMPLETED SUCCESSFULLY!\n');
close_system('IEHS_Main', 0);
close_system('IEHS_v1', 0);

%% ======================================================================== Helper Functions
function S = run_case(mdl, cid, mode, en_bat, en_tes, en_iner, t_stop, max_step, label)
load_system(mdl);
set_param([mdl '/Scenario/cid'],   'Value', num2str(cid));
set_param([mdl '/EMS/mode'],       'Value', num2str(mode));
set_param([mdl '/EMS/enable_bat'], 'Value', num2str(en_bat));
set_param([mdl '/EMS/enable_tes'], 'Value', num2str(en_tes));
set_param([mdl '/Thermal/Net'],    'enable_inertia', num2str(en_iner));
set_param(mdl, 'StopTime', num2str(t_stop), 'MaxStep', num2str(max_step));

fprintf('  -> Running %-44s ... ', label);
tic;
out = sim(mdl);
dt  = toc;

t  = out.get('P_load_log').time(:);
g1 = @(nm) extract_sig(out, nm, 1, t);
gm = @(nm, w) extract_sig(out, nm, w, t);

S.label      = label;
S.t          = t;
S.P_load     = g1('P_load_log');
S.P_pv       = g1('P_pv_log');
S.P_gt       = g1('P_gt_log');
S.P_bat      = g1('P_bat_log');
S.P_eb       = g1('P_eb_log');
S.P_slack    = g1('P_slack_log');
S.Q_slack    = g1('Q_slack_log');
S.P_loss     = g1('P_loss_log');
S.SOC        = g1('SOC_log');
S.V_bus      = gm('V_bus_log', 33);
S.exh        = gm('exh_log', 3);
S.gt_diag    = gm('gt_diag_log', 6);
S.T_pri_sup  = g1('T_pri_sup_log') - 273.15;
S.T_pri_ret  = g1('T_pri_ret_log') - 273.15;
S.T_sec_sup  = g1('T_sec_sup_log') - 273.15;
S.T_sec_ret  = g1('T_sec_ret_log') - 273.15;
S.Q_rec      = g1('Q_rec_log');
S.Q_eb       = g1('Q_eb_log');
S.Q_hx       = g1('Q_hx_log');
S.Q_tes      = g1('Q_tes_log');
S.SOC_t      = g1('SOC_t_log');
S.T_node     = gm('T_node_log', 6) - 273.15;
S.Q_del      = gm('Q_del_log', 3);
S.Q_load     = gm('Q_load_log', 3);
S.Q_loss_net = g1('Q_loss_net_log');
S.T_wall_hx  = gm('T_wall_hx_log', 3) - 273.15;
S.T_tes_lay  = gm('T_tes_layers_log', 5) - 273.15;
S.G          = g1('G_log');
S.T_amb      = g1('T_amb_log') - 273.15;
S.T_stack    = g1('T_stack_log') - 273.15;

fprintf('done (%.2f s, Vmin=%.4f pu, Tsec=%.1f..%.1f C)\n', ...
    dt, min(S.V_bus(:)), min(S.T_sec_sup), max(S.T_sec_sup));
end

function v = extract_sig(out, name, w, t)
d = out.get(name);
tv = d.time(:);
raw = d.signals.values;
nv = numel(tv);
if w == 1
    v = squeeze(raw); v = v(:);
else
    s = size(raw);
    if numel(s) == 3
        v = reshape(raw, w, nv).';
    elseif s(1) == nv
        v = raw;
    elseif s(2) == nv
        v = raw.';
    else
        v = reshape(raw, nv, w);
    end
end
if nv ~= numel(t)
    v = interp1(tv, v, t, 'previous', 'extrap');
end
end

function m = compute_metrics(S, P)
t = S.t;
int_kWh = @(y) trapz(t, y) / 3.6e6;
m.P_slack_peak_kW = max(S.P_slack) / 1e3;
m.P_slack_std_kW  = std(S.P_slack) / 1e3;
m.E_grid_MWh      = int_kWh(max(S.P_slack, 0)) / 1e3;
m.E_loss_kWh      = int_kWh(S.P_loss);
m.V_min_pu        = min(S.V_bus(:));
m.V_max_pu        = max(S.V_bus(:));
m.T_sec_mean_C    = mean(S.T_sec_sup);
m.T_sec_rmse_K    = sqrt(mean((S.T_sec_sup - 70.0).^2));
m.Q_rec_MWh       = int_kWh(S.Q_rec) / 1e3;
m.Q_eb_MWh        = int_kWh(S.Q_eb) / 1e3;
m.Q_del_MWh       = int_kWh(sum(S.Q_del, 2)) / 1e3;
m.Q_unmet_kWh     = int_kWh(max(sum(S.Q_load, 2) - sum(S.Q_del, 2), 0));
E_gt_kWh          = int_kWh(S.P_gt);
E_fuel_kWh        = int_kWh(S.exh(:,1) * P.GT.v2.LHV);
m.GT_eta_pct      = 100 * E_gt_kWh / max(E_fuel_kWh, 1);
m.Fuel_ton        = trapz(t, S.exh(:,1)) / 1e3;
% Overall CHP+IEHS energy utilization efficiency: (useful electric + useful heat) / (fuel + net grid + PV)
E_load_kWh        = int_kWh(S.P_load);
E_pv_kWh          = int_kWh(S.P_pv);
E_grid_net_kWh    = int_kWh(S.P_slack);
m.Sys_eff_pct     = 100 * (E_load_kWh + m.Q_del_MWh*1e3) / max(E_fuel_kWh + max(E_grid_net_kWh,0) + E_pv_kWh, 1);
m.CO2_ton         = (max(E_grid_net_kWh,0) * P.ENV.EF_grid + E_fuel_kWh * P.ENV.EF_gas) / 1e3;
end

%% ======================================================================== Plotting Functions
function plot_fig01_inputs(dat, fig_dir)
h = dat.t_sec / 3600;
f = figure('Visible', 'off', 'Position', [100 100 1000 720]);
subplot(2,2,1);
plot(h, dat.P_tot_W/1e3, 'k', 'LineWidth', 1.8); hold on;
plot(h, dat.kE(:,1)*1415, '--', h, dat.kE(:,2)*1380, '-.', h, dat.kE(:,3)*920, ':');
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Electric Load (kW)');
legend('Total (IEEE 33)', 'Zone 1 (Academic)', 'Zone 2 (Lab)', 'Zone 3 (Dorm)', 'Location', 'best');
title('(a) 24h Campus Electric Load (BDG2 Crow -> IEEE 33)');

subplot(2,2,2);
plot(h, dat.Q_tot_W/1e3, 'r', 'LineWidth', 1.8); hold on;
plot(h, dat.Q_nodes_W(:,1)/1e3, '--', h, dat.Q_nodes_W(:,2)/1e3, '-.', h, dat.Q_nodes_W(:,3)/1e3, ':');
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Thermal Load (kW)');
legend('Total Heat', 'H4 (Keisha)', 'H5 (Omer)', 'H6 (Winston)', 'Location', 'best');
title('(b) 24h Campus Thermal Load (HPR = 0.557)');

subplot(2,2,3);
area(h, dat.G_Wm2, 'FaceColor', [1.0 0.82 0.35], 'EdgeColor', [0.85 0.45 0.0], 'LineWidth', 1.5);
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('GHI (W/m^2)');
title('(c) Solar Irradiance (NASA POWER, 2016-03-18)');

subplot(2,2,4);
plot(h, dat.T_amb_K - 273.15, 'b-o', 'MarkerSize', 3.5, 'LineWidth', 1.5);
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Ambient Temp (^{\circ}C)');
title('(d) Ambient Temperature (BDG2 Crow Weather)');

exportgraphics(f, fullfile(fig_dir, 'fig01_typical_day_inputs.png'), 'Resolution', 300);
close(f);
end

function plot_fig02_cloud(S, fig_dir)
tm = S.t / 60;
f = figure('Visible', 'off', 'Position', [100 100 1000 580]);
subplot(2,1,1);
plot(tm, S.P_pv/1e3, 'Color', [0.92 0.60 0.0], 'LineWidth', 1.7); hold on;
plot(tm, S.P_bat/1e3, 'b', 'LineWidth', 1.7);
plot(tm, S.P_gt/1e3, 'r', 'LineWidth', 1.6);
plot(tm, S.P_slack/1e3, 'k--', 'LineWidth', 1.4);
xline(40, ':k'); xline(45, ':k');
grid on; xlim([25 70]); xlabel('Time (min)'); ylabel('Power (kW)');
legend('PV Output', 'Battery (Fast Comp.)', 'GT_v2 (Slow Ramp)', 'Grid Slack', 'Location', 'best');
title('Exp 1: Multi-Timescale Power Response to 5-min PV Cloud Dip (650 -> 120 W/m^2)');

subplot(2,1,2);
plot(tm, S.V_bus(:,14), 'Color', [0.92 0.60 0.0], 'LineWidth', 1.6); hold on;
plot(tm, S.V_bus(:,18), 'b', 'LineWidth', 1.7);
plot(tm, S.V_bus(:,30), 'm', 'LineWidth', 1.5);
plot(tm, min(S.V_bus, [], 2), 'k--', 'LineWidth', 1.2);
yline(0.95, ':r', '0.95 pu');
grid on; xlim([25 70]); xlabel('Time (min)'); ylabel('Bus Voltage (pu)');
legend('Bus 14 (PV1)', 'Bus 18 (Battery)', 'Bus 30 (PV2)', 'Grid Min Voltage', 'Location', 'best');
title('IEEE 33-Bus Key Node Voltage Transients During Cloud Dip');

exportgraphics(f, fullfile(fig_dir, 'fig02_exp1_cloud_dip.png'), 'Resolution', 300);
close(f);
end

function plot_fig03_steps(Sa, Sb, fig_dir)
ta = Sa.t / 60; tb = Sb.t / 60;
f = figure('Visible', 'off', 'Position', [100 100 1050 620]);
subplot(2,2,1);
plot(ta, Sa.P_load/1e3, 'k', ta, Sa.P_gt/1e3, 'r', ta, Sa.P_bat/1e3, 'b', ta, Sa.P_slack/1e3, '--');
grid on; xlim([20 110]); xlabel('Time (min)'); ylabel('Power (kW)');
legend('P_{load}', 'P_{GT}', 'P_{Bat}', 'P_{Slack}', 'Location', 'best');
title('(a) Exp 2a: Electric Step (+460 kW) Power Allocation');

subplot(2,2,2);
plot(ta, Sa.Q_rec/1e3, 'r', ta, Sa.Q_eb/1e3, 'b', ta, Sa.Q_tes/1e3, 'g', ta, Sa.Q_hx/1e3, 'k--');
grid on; xlim([20 110]); xlabel('Time (min)'); ylabel('Thermal Power (kW)');
legend('Q_{rec}', 'Q_{EB}', 'Q_{TES}', 'Q_{HX}', 'Location', 'best');
title('(b) Exp 2a: Electric -> Thermal Cross-Vector Coupling');

subplot(2,2,3);
plot(tb, sum(Sb.Q_load,2)/1e3, 'k', tb, Sb.Q_rec/1e3, 'r', tb, Sb.Q_eb/1e3, 'b', tb, Sb.Q_tes/1e3, 'g');
grid on; xlim([20 110]); xlabel('Time (min)'); ylabel('Thermal Power (kW)');
legend('Q_{load}', 'Q_{rec}', 'Q_{EB}', 'Q_{TES}', 'Location', 'best');
title('(c) Exp 2b: Thermal Step (+300 kW) Heat Balance');

subplot(2,2,4);
yyaxis left;
plot(tb, Sb.P_gt/1e3, 'r', tb, Sb.P_eb/1e3, 'b', tb, Sb.P_slack/1e3, 'k--');
ylabel('Electric Power (kW)');
yyaxis right;
plot(tb, min(Sb.V_bus,[],2), 'm', 'LineWidth', 1.5);
ylabel('IEEE 33 V_{min} (pu)');
grid on; xlim([20 110]); xlabel('Time (min)');
legend('P_{GT}', 'P_{EB}', 'P_{Slack}', 'V_{min}', 'Location', 'best');
title('(d) Exp 2b: Thermal -> Electric Coupling & Grid Voltage');

exportgraphics(f, fullfile(fig_dir, 'fig03_exp2_electric_heat_steps.png'), 'Resolution', 300);
close(f);
end

function plot_fig04_dynhx(S, fig_dir)
tm = S.t / 60;
f = figure('Visible', 'off', 'Position', [100 100 1050 640]);
subplot(2,2,1);
plot(tm, S.T_pri_sup, 'r', 'LineWidth', 1.6); hold on;
plot(tm, S.T_pri_ret, 'r--', 'LineWidth', 1.4);
plot(tm, S.T_sec_sup, 'b', 'LineWidth', 1.6);
plot(tm, S.T_sec_ret, 'b--', 'LineWidth', 1.4);
grid on; xlim([25 105]); xlabel('Time (min)'); ylabel('Temperature (^{\circ}C)');
legend('T_{pri,in} (Hot In)', 'T_{pri,out} (Hot Out)', 'T_{sec,out} (Cold Out)', 'T_{sec,in} (Cold In)', 'Location', 'best');
title('(a) DynHX Counter-Flow Primary & Secondary Terminal Temps');

subplot(2,2,2);
plot(tm, S.T_wall_hx(:,1), 'b', tm, S.T_wall_hx(:,2), 'g', tm, S.T_wall_hx(:,3), 'r');
grid on; xlim([25 105]); xlabel('Time (min)'); ylabel('Metal Wall Temp (^{\circ}C)');
legend('Segment 1 (Cold End)', 'Segment 2 (Mid)', 'Segment 3 (Hot End)', 'Location', 'best');
title('(b) DynHX 3-Segment Metal Wall Thermal Dynamics');

subplot(2,2,3);
plot(tm, S.Q_hx/1e3, 'k', 'LineWidth', 1.7); hold on;
plot(tm, sum(S.Q_del,2)/1e3, 'r--', 'LineWidth', 1.5);
plot(tm, (S.Q_rec + S.Q_eb + S.Q_tes)/1e3, 'b:', 'LineWidth', 1.4);
grid on; xlim([25 105]); xlabel('Time (min)'); ylabel('Heat Rate (kW)');
legend('Q_{HX} (Transferred)', 'Q_{del} (End-Users)', 'Q_{pri,src} (Total Primary)', 'Location', 'best');
title('(c) Primary Source -> DynHX -> End-User Heat Transfer');

subplot(2,2,4);
plot(tm, S.T_node(:,1), 'k', 'LineWidth', 1.6); hold on;
plot(tm, S.T_node(:,4), 'b', tm, S.T_node(:,5), 'g', tm, S.T_node(:,6), 'r');
grid on; xlim([25 105]); xlabel('Time (min)'); ylabel('Supply Temp (^{\circ}C)');
legend('H1 (HX Outlet)', 'H4 (417 s lag)', 'H5 (508 s lag)', 'H6 (623 s lag)', 'Location', 'best');
title('(d) 6-Node HeatNet Terminal Supply Temperature Delays');

exportgraphics(f, fullfile(fig_dir, 'fig04_dynhx_3seg_dynamics.png'), 'Resolution', 300);
close(f);
end

function plot_fig05_24h_coord(S, fig_dir)
th = S.t / 3600;
f = figure('Visible', 'off', 'Position', [100 100 1050 680]);
subplot(2,2,1);
plot(th, S.P_load/1e3, 'k', 'LineWidth', 1.8); hold on;
plot(th, S.P_gt/1e3, 'r', 'LineWidth', 1.5);
plot(th, S.P_pv/1e3, 'Color', [0.92 0.60 0.0], 'LineWidth', 1.5);
plot(th, S.P_bat/1e3, 'b', 'LineWidth', 1.4);
plot(th, S.P_slack/1e3, 'Color', [0.45 0.45 0.45], 'LineStyle', '--', 'LineWidth', 1.4);
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Power (kW)');
legend('P_{load}', 'P_{GT}', 'P_{PV}', 'P_{Bat}', 'P_{Grid}', 'Location', 'best');
title('(a) 24h Electrical Power Balance (Coordinated EMS)');

subplot(2,2,2);
plot(th, sum(S.Q_load,2)/1e3, 'k', 'LineWidth', 1.8); hold on;
plot(th, S.Q_rec/1e3, 'r', 'LineWidth', 1.5);
plot(th, S.Q_eb/1e3, 'b', 'LineWidth', 1.5);
plot(th, S.Q_tes/1e3, 'g', 'LineWidth', 1.5);
plot(th, S.Q_hx/1e3, 'm--', 'LineWidth', 1.3);
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Heat (kW)');
legend('Q_{load}', 'Q_{rec}', 'Q_{EB}', 'Q_{TES}', 'Q_{HX}', 'Location', 'best');
title('(b) 24h Thermal Power Balance');

subplot(2,2,3);
plot(th, S.SOC, 'b', 'LineWidth', 1.7); hold on;
plot(th, S.SOC_t, 'r', 'LineWidth', 1.7);
yline(0.15, ':k'); yline(0.90, ':k');
grid on; xlim([0 24]); ylim([0 1]); xlabel('Time (h)'); ylabel('SOC (-)');
legend('Battery SOC', 'Stratified TES SOC_t', 'Location', 'best');
title('(c) 24h Dual-Storage State of Charge');

subplot(2,2,4);
plot(th, S.T_tes_lay(:,1), 'r', th, S.T_tes_lay(:,2), 'm', ...
     th, S.T_tes_lay(:,3), 'g', th, S.T_tes_lay(:,4), 'c', th, S.T_tes_lay(:,5), 'b');
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Layer Temp (^{\circ}C)');
legend('Layer 1 (Top)', 'Layer 2', 'Layer 3', 'Layer 4', 'Layer 5 (Bottom)', 'Location', 'best');
title('(d) 5-Node Stratified TES Tank Temperature Evolution');

exportgraphics(f, fullfile(fig_dir, 'fig05_exp3_24h_power_heat.png'), 'Resolution', 300);
close(f);
end

function plot_fig06_ieee33_voltage(S, net, dat, fig_dir)
% Compare No-DG IEEE 33 voltage profile at peak hour vs With-IEHS at noon (12h) & peak (15h)
res_nodg = pf33_bfs(net.Pd_W, net.Qd_Var, net);
i_noon = find(S.t >= 12*3600, 1);
i_peak = find(S.t >= 15*3600, 1);
i_nigh = find(S.t >= 3*3600,  1);

f = figure('Visible', 'off', 'Position', [100 100 1050 480]);
subplot(1,2,1);
b = 1:33;
plot(b, res_nodg.Vmag, 'k--o', 'MarkerSize', 3.5, 'LineWidth', 1.6); hold on;
plot(b, S.V_bus(i_noon,:), 'Color', [0.92 0.55 0.0], 'LineWidth', 1.7);
plot(b, S.V_bus(i_peak,:), 'b', 'LineWidth', 1.7);
plot(b, S.V_bus(i_nigh,:), 'g-.', 'LineWidth', 1.4);
yline(0.95, ':r', '0.95 pu limit');
grid on; xlim([1 33]); ylim([0.90 1.02]);
xlabel('IEEE 33 Bus Index'); ylabel('Voltage Magnitude (pu)');
legend('No-DG Benchmark (Peak)', 'With IEHS @ 12:00 (PV Peak)', 'With IEHS @ 15:00 (Load Peak)', 'With IEHS @ 03:00 (Night)', 'Location', 'southwest');
title('(a) IEEE 33 Spatial Voltage Profile Comparison');

subplot(1,2,2);
th = S.t / 3600;
plot(th, S.V_bus(:,6),  'r', 'LineWidth', 1.5); hold on;
plot(th, S.V_bus(:,14), 'Color', [0.92 0.60 0.0], 'LineWidth', 1.5);
plot(th, S.V_bus(:,18), 'b', 'LineWidth', 1.7);
plot(th, S.V_bus(:,30), 'm', 'LineWidth', 1.5);
plot(th, S.V_bus(:,33), 'k--', 'LineWidth', 1.4);
yline(0.95, ':r');
grid on; xlim([0 24]); ylim([0.93 1.02]);
xlabel('Time (h)'); ylabel('Voltage Magnitude (pu)');
legend('Bus 6 (GT+EB)', 'Bus 14 (PV1)', 'Bus 18 (Bat)', 'Bus 30 (PV2)', 'Bus 33 (End)', 'Location', 'best');
title('(b) 24h Key Node Voltage Trajectory (With IEHS)');

exportgraphics(f, fullfile(fig_dir, 'fig06_exp3_ieee33_voltage.png'), 'Resolution', 300);
close(f);
end

function plot_fig07_strategies(S_ftl, S_fel, S_crd, T_metrics, fig_dir)
f = figure('Visible', 'off', 'Position', [100 100 1050 640]);
subplot(2,2,1);
plot(S_ftl.t/3600, S_ftl.P_slack/1e3, 'b', S_fel.t/3600, S_fel.P_slack/1e3, 'r--', S_crd.t/3600, S_crd.P_slack/1e3, 'k', 'LineWidth', 1.5);
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Grid Import P_{slack} (kW)');
legend('FTL (Mode 1)', 'FEL (Mode 2)', 'Coordinated (Mode 3)', 'Location', 'best');
title('(a) 24h External Grid Import Comparison');

subplot(2,2,2);
plot(S_ftl.t/3600, min(S_ftl.V_bus,[],2), 'b', S_fel.t/3600, min(S_fel.V_bus,[],2), 'r--', S_crd.t/3600, min(S_crd.V_bus,[],2), 'k', 'LineWidth', 1.5);
yline(0.95, ':r');
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Grid V_{min} (pu)');
legend('FTL', 'FEL', 'Coordinated', 'Location', 'best');
title('(b) Minimum Bus Voltage Across IEEE 33');

subplot(2,2,3);
plot(S_ftl.t/3600, S_ftl.T_sec_sup, 'b', S_fel.t/3600, S_fel.T_sec_sup, 'r--', S_crd.t/3600, S_crd.T_sec_sup, 'k', 'LineWidth', 1.5);
yline(70, ':g', 'Setpoint 70 C');
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Secondary Supply Temp (^{\circ}C)');
legend('FTL', 'FEL', 'Coordinated', 'Location', 'best');
title('(c) Secondary Supply Temperature Stability');

subplot(2,2,4);
vals = [T_metrics.P_slack_peak_kW(1:3), T_metrics.E_loss_kWh(1:3), T_metrics.CO2_ton(1:3)*100];
bar(categorical({'FTL','FEL','Coordinated'}), [T_metrics.P_slack_peak_kW(1:3)/1e3, T_metrics.E_loss_kWh(1:3)/1e3, T_metrics.Sys_eff_pct(1:3)/100]);
grid on; ylabel('Normalized Metric');
legend('Peak Grid Import (MW)', 'Daily Grid Loss (MWh)', 'System Eff. (p.u.)', 'Location', 'best');
title('(d) Quantitative Strategy Metrics Summary');

exportgraphics(f, fullfile(fig_dir, 'fig07_exp4_strategy_comparison.png'), 'Resolution', 300);
close(f);
end

function plot_fig08_ablations(S_iner, S_noin, S_ns, S_bo, S_full, fig_dir)
f = figure('Visible', 'off', 'Position', [100 100 1050 620]);
subplot(2,2,1);
plot(S_iner.t/60, S_iner.T_node(:,6), 'b', 'LineWidth', 1.7); hold on;
plot(S_noin.t/60, S_noin.T_node(:,6), 'r--', 'LineWidth', 1.5);
grid on; xlim([30 105]); xlabel('Time (min)'); ylabel('H6 Supply Temp (^{\circ}C)');
legend('With Pipe Thermal Inertia', 'Without Inertia (Quasi-Steady)', 'Location', 'best');
title('(a) Exp 5a: Pipe Thermal Inertia Effect on Far-End Node H6');

subplot(2,2,2);
plot(S_iner.t/60, S_iner.T_sec_ret, 'b', 'LineWidth', 1.7); hold on;
plot(S_noin.t/60, S_noin.T_sec_ret, 'r--', 'LineWidth', 1.5);
grid on; xlim([30 105]); xlabel('Time (min)'); ylabel('Return Temp T_{sec,ret} (^{\circ}C)');
legend('With Inertia', 'Without Inertia', 'Location', 'best');
title('(b) Exp 5a: Secondary Return Temp Damping by Pipe Buffering');

subplot(2,2,3);
plot(S_ns.t/3600, S_ns.P_slack/1e3, 'r:', 'LineWidth', 1.5); hold on;
plot(S_bo.t/3600, S_bo.P_slack/1e3, 'b--', 'LineWidth', 1.5);
plot(S_full.t/3600, S_full.P_slack/1e3, 'k', 'LineWidth', 1.7);
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Grid Import P_{slack} (kW)');
legend('No Storage', 'Battery Only', 'Battery + Stratified TES', 'Location', 'best');
title('(c) Exp 5b: Storage Ablation on 24h Grid Import');

subplot(2,2,4);
plot(S_ns.t/3600, S_ns.Q_eb/1e3, 'r:', 'LineWidth', 1.5); hold on;
plot(S_bo.t/3600, S_bo.Q_eb/1e3, 'b--', 'LineWidth', 1.5);
plot(S_full.t/3600, S_full.Q_eb/1e3, 'k', 'LineWidth', 1.7);
grid on; xlim([0 24]); xlabel('Time (h)'); ylabel('Electric Boiler Heat Q_{EB} (kW)');
legend('No Storage', 'Battery Only', 'Battery + Stratified TES', 'Location', 'best');
title('(d) Exp 5b: TES Peak-Shaving Relief on Electric Boiler');

exportgraphics(f, fullfile(fig_dir, 'fig08_exp5_ablations.png'), 'Resolution', 300);
close(f);
end

function plot_fig09_gt_fidelity(S1, S2, fig_dir)
t1 = S1.t / 60; t2 = S2.t / 60;
f = figure('Visible', 'off', 'Position', [100 100 1050 620]);
subplot(2,2,1);
plot(t1, S1.P_gt/1e3, 'k--', t2, S2.P_gt/1e3, 'r', 'LineWidth', 1.6);
grid on; xlim([0 120]); xlabel('Time (min)'); ylabel('GT Power (kW)');
legend('GT\_v1 (Characteristic)', 'GT\_v2 (Component)', 'Location', 'best');
title('(a) Gas Turbine Electrical Output');

subplot(2,2,2);
plot(t1, S1.exh(:,1), 'k--', t2, S2.exh(:,1), 'r', 'LineWidth', 1.6);
grid on; xlim([0 120]); xlabel('Time (min)'); ylabel('Fuel Flow m_f (kg/s)');
legend('GT\_v1', 'GT\_v2', 'Location', 'best');
title('(b) Natural Gas Mass Flow Rate');

subplot(2,2,3);
plot(t1, S1.exh(:,2)-273.15, 'k--', t2, S2.exh(:,2)-273.15, 'r', 'LineWidth', 1.6);
grid on; xlim([0 120]); xlabel('Time (min)'); ylabel('Exhaust Temp (^{\circ}C)');
legend('GT\_v1', 'GT\_v2', 'Location', 'best');
title('(c) Recuperator Outlet Exhaust Temperature');

subplot(2,2,4);
yyaxis left;
plot(t2, S2.gt_diag(:,2), 'r', 'LineWidth', 1.6);
yline(1280, ':r', 'TIT max');
ylabel('GT\_v2 TIT (K)');
yyaxis right;
plot(t1, S1.Q_rec/1e3, 'k--', t2, S2.Q_rec/1e3, 'b', 'LineWidth', 1.5);
ylabel('Recovered Heat Q_{rec} (kW)');
grid on; xlim([0 120]); xlabel('Time (min)');
legend('GT\_v2 TIT', 'TIT Limit', 'Q_{rec} (GT\_v1)', 'Q_{rec} (GT\_v2)', 'Location', 'best');
title('(d) GT\_v2 TIT Safety Envelope & Waste Heat Recovery');

exportgraphics(f, fullfile(fig_dir, 'fig09_exp5_gt_v1_vs_v2.png'), 'Resolution', 300);
close(f);
end
