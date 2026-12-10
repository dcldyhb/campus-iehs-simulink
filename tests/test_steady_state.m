%% TEST_STEADY_STATE  Build IEHS_Main.slx & IEHS_v1.slx and run Exp 0 steady-state conservation check
clear; clc;
proj_root = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(proj_root, 'init.m'));

build_model('GT_v2', 'IEHS_Main');
build_model('GT_v1', 'IEHS_v1');

%% Run Exp 0 (cid = 0, steady benchmark, 7200 s) on IEHS_Main
mdl = 'IEHS_Main';
load_system(mdl);
set_param([mdl '/Scenario/cid'],   'Value', '0');
set_param([mdl '/EMS/mode'],       'Value', '3');
set_param([mdl '/EMS/enable_bat'], 'Value', '1');
set_param([mdl '/EMS/enable_tes'], 'Value', '1');
set_param([mdl '/Thermal/Net'],    'enable_inertia', '1');
set_param(mdl, 'StopTime', '7200', 'MaxStep', '10');

fprintf('\nRunning Exp 0 (Steady-State Benchmark, 7200 s) on IEHS_Main...\n');
tic;
out = sim(mdl);
fprintf('Simulation completed in %.2f s.\n', toc);

t  = out.get('P_load_log').time(:);
g1 = @(nm) get_sig(out, nm, 1, t);
gm = @(nm, w) get_sig(out, nm, w, t);

Pl   = g1('P_load_log');
Ppv  = g1('P_pv_log');
Pgt  = g1('P_gt_log');
Pbat = g1('P_bat_log');
Peb  = g1('P_eb_log');
Psl  = g1('P_slack_log');
Plos = g1('P_loss_log');
Vb   = gm('V_bus_log', 33);

Tps  = g1('T_pri_sup_log') - 273.15;
Tpr  = g1('T_pri_ret_log') - 273.15;
Tss  = g1('T_sec_sup_log') - 273.15;
Tsr  = g1('T_sec_ret_log') - 273.15;
Qrec = g1('Q_rec_log');
Qeb  = g1('Q_eb_log');
Qhx  = g1('Q_hx_log');
Qtes = g1('Q_tes_log');
Qdel = sum(gm('Q_del_log', 3), 2);
Qlod = sum(gm('Q_load_log', 3), 2);
Qlos = g1('Q_loss_net_log');
Tw   = gm('T_wall_hx_log', 3) - 273.15;
dg   = gm('gt_diag_log', 6);
ex   = gm('exh_log', 3);

% Check final steady state (t = 7200 s)
e_elec = (Pgt(end) + Ppv(end) + Pbat(end) + Psl(end)) - (Pl(end) + Peb(end) + Plos(end));
e_pri  = (Qrec(end) + Qeb(end) + Qtes(end)) - Qhx(end);
e_sec  = Qhx(end) - (Qdel(end) + Qlos(end));

fprintf('\n=== Exp 0 Steady-State Audit (t = 7200 s) ===\n');
fprintf('Electrical [kW]: P_load=%.1f, P_eb=%.1f, P_loss=%.2f | P_gt=%.1f, P_pv=%.1f, P_bat=%.1f, P_slack=%.1f\n', ...
    Pl(end)/1e3, Peb(end)/1e3, Plos(end)/1e3, Pgt(end)/1e3, Ppv(end)/1e3, Pbat(end)/1e3, Psl(end)/1e3);
fprintf('  -> Electrical power balance error : %.4f kW (%.4f%%)\n', e_elec/1e3, 100*abs(e_elec)/Pl(end));
fprintf('  -> IEEE 33 bus voltage range      : %.4f .. %.4f pu\n', min(Vb(end,:)), max(Vb(end,:)));
fprintf('GT_v2 state    : TIT=%.1f K, T_exh=%.1f C, eta_el=%.2f%%, m_f=%.4f kg/s\n', ...
    dg(end,2), ex(end,2)-273.15, 100*dg(end,6), ex(end,1));
fprintf('Thermal [kW]   : Q_rec=%.1f, Q_eb=%.1f, Q_tes=%.1f -> Q_hx=%.1f -> Q_del=%.1f (demand %.1f) + Q_loss=%.1f\n', ...
    Qrec(end)/1e3, Qeb(end)/1e3, Qtes(end)/1e3, Qhx(end)/1e3, Qdel(end)/1e3, Qlod(end)/1e3, Qlos(end)/1e3);
fprintf('  -> Primary loop balance err (vs HX) : %.2f kW (%.3f%%)\n', e_pri/1e3, 100*abs(e_pri)/Qhx(end));
fprintf('  -> Secondary loop balance err       : %.2f kW (%.3f%%)\n', e_sec/1e3, 100*abs(e_sec)/Qhx(end));
fprintf('Temperatures   : Primary %.2f/%.2f C | DynHX Wall [%.1f, %.1f, %.1f] C | Secondary %.2f/%.2f C\n', ...
    Tps(end), Tpr(end), Tw(end,1), Tw(end,2), Tw(end,3), Tss(end), Tsr(end));

assert(abs(e_elec)/Pl(end) < 0.005, 'Electrical power balance error > 0.5%%!');
assert(abs(e_pri)/Qhx(end) < 0.02, 'Primary thermal balance error > 2%%!');
assert(abs(e_sec)/Qhx(end) < 0.02, 'Secondary thermal balance error > 2%%!');
assert(abs(Tss(end) - 70.0) < 2.5, 'Secondary supply temp far from 70 C setpoint!');
assert(min(Vb(end,:)) > 0.93 && max(Vb(end,:)) < 1.05, 'Bus voltage out of normal band!');
fprintf('\nPASS: Exp 0 steady-state energy conservation verified!\n');

function v = get_sig(out, name, w, t)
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
