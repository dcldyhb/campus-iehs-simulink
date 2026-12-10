%% TEST_PF33  Verify IEEE 33-bus BFS AC power flow against Baran & Wu (1989) benchmark
clear; clc;
run(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'init.m'));

net = ieee33_data();
res0 = pf33_bfs(net.Pd_W, net.Qd_Var, net);

[vmin, imin] = min(res0.Vmag);
errP = abs(res0.P_slack_W - sum(net.Pd_W) - res0.P_loss_W);
errQ = abs(res0.Q_slack_Var - sum(net.Qd_Var) - res0.Q_loss_Var);

fprintf('=== IEEE 33-Bus BFS Verification ===\n');
fprintf('Iterations  : %d (max |dV| = %.2e pu)\n', res0.iter, res0.max_dV);
fprintf('Min voltage : %.6f pu at Bus %d  (Benchmark: 0.913091 pu at Bus 18)\n', vmin, imin);
fprintf('Bus 33 volt : %.6f pu            (Benchmark: 0.916590 pu)\n', res0.Vmag(33));
fprintf('Active loss : %.4f kW            (Benchmark: 202.6771 kW)\n', res0.P_loss_W/1e3);
fprintf('React. loss : %.4f kVar          (Benchmark: 135.1410 kVar)\n', res0.Q_loss_Var/1e3);
fprintf('Balance err : dP = %.2e W, dQ = %.2e Var\n', errP, errQ);

assert(abs(vmin - 0.913091) < 1e-4 && imin == 18, 'Min voltage mismatch!');
assert(abs(res0.P_loss_W/1e3 - 202.6771) < 0.05, 'Active loss mismatch!');
assert(errP < 1e-4 && errQ < 1e-4, 'Power balance error too large!');

% Also convert typical_day_24h.csv -> typical_day_24h.mat cleanly for Simulink
proj_root = fileparts(fileparts(mfilename('fullpath')));
csv_file = fullfile(proj_root, 'data', 'typical_day_24h.csv');
mat_file = fullfile(proj_root, 'data', 'typical_day_24h.mat');
if isfile(csv_file)
    T_day = readtable(csv_file);
    t_sec     = T_day.t_sec;
    kE        = [T_day.kE1, T_day.kE2, T_day.kE3];
    kH        = [T_day.kH1, T_day.kH2, T_day.kH3];
    Q_nodes_W = [T_day.Q_H4_kW, T_day.Q_H5_kW, T_day.Q_H6_kW] * 1e3;
    P_tot_W   = T_day.P_tot_kW * 1e3;
    Q_tot_W   = T_day.Q_tot_kW * 1e3;
    G_Wm2     = T_day.G_Wm2;
    T_amb_K   = T_day.T_amb_K;
    save(mat_file, 'T_day', 't_sec', 'kE', 'kH', 'Q_nodes_W', 'P_tot_W', 'Q_tot_W', 'G_Wm2', 'T_amb_K');
    fprintf('Saved MAT dataset: %s (%d hourly points)\n', mat_file, numel(t_sec));
end

fprintf('PASS: test_pf33 succeeded.\n');
