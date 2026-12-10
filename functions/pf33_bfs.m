function res = pf33_bfs(P_net_W, Q_net_Var, net)
%PF33_BFS  Backward-Forward Sweep (BFS) AC power flow for IEEE 33-bus radial grid.
%   Inputs:
%     P_net_W   - 33x1 net active LOAD at each bus [W] (Load - Generation; bus 1 ignored)
%     Q_net_Var - 33x1 net reactive LOAD at each bus [Var] (Load - Generation; bus 1 ignored)
%     net       - struct from ieee33_data()
%
%   Outputs (struct res):
%     V, Vmag, Vang_deg          - 33x1 bus voltage (complex pu, magnitude pu, angle deg)
%     Ibr_pu, Ibr_A              - 32x1 branch current (complex pu, magnitude A)
%     Pbr_W, Qbr_Var, Ploss_br   - 32x1 sending-end branch flow & active loss [W, Var, W]
%     P_slack_W, Q_slack_Var     - slack bus (Bus 1) power injection [W, Var]
%     P_loss_W, Q_loss_Var       - total active & reactive grid loss [W, Var]
%     iter, max_dV               - iterations & final voltage mismatch [pu]

Sbase = net.Sbase;
fbus  = net.fbus;
tbus  = net.tbus;
Z_pu  = net.R_pu + 1i * net.X_pu;

P_pu = P_net_W(:) / Sbase;
Q_pu = Q_net_Var(:) / Sbase;
P_pu(1) = 0;
Q_pu(1) = 0;

V = ones(33, 1) + 0i;
Ibr = zeros(32, 1) + 0i;
I_sum = zeros(33, 1) + 0i;

max_iter = 50;
tol = 1e-10;
iter = 0;
max_dV = inf;

for it = 1:max_iter
    iter = it;
    V_old = V;

    % 1. Nodal load current injections
    I_sum = conj((P_pu + 1i * Q_pu) ./ V);
    I_sum(1) = 0;

    % 2. Backward sweep (leaves -> root, KCL)
    for k = 32:-1:1
        f = fbus(k);
        t = tbus(k);
        Ibr(k) = I_sum(t);
        I_sum(f) = I_sum(f) + Ibr(k);
    end

    % 3. Forward sweep (root -> leaves, KVL)
    V(1) = 1.0 + 0i;
    for k = 1:32
        f = fbus(k);
        t = tbus(k);
        V(t) = V(f) - Ibr(k) * Z_pu(k);
    end

    max_dV = max(abs(V - V_old));
    if max_dV < tol
        break;
    end
end

% Final sweep for exact consistency between V and branch currents
I_sum = conj((P_pu + 1i * Q_pu) ./ V);
I_sum(1) = 0;
for k = 32:-1:1
    f = fbus(k);
    t = tbus(k);
    Ibr(k) = I_sum(t);
    I_sum(f) = I_sum(f) + Ibr(k);
end

S_slack   = V(1) * conj(I_sum(1)) * Sbase;
S_br_from = V(fbus) .* conj(Ibr) * Sbase;
Ploss_br  = (abs(Ibr).^2 .* net.R_pu) * Sbase;
Qloss_br  = (abs(Ibr).^2 .* net.X_pu) * Sbase;

res.V           = V;
res.Vmag        = abs(V);
res.Vang_deg    = angle(V) * (180 / pi);
res.Ibr_pu      = Ibr;
res.Ibr_A       = abs(Ibr) * net.Ibase;
res.Pbr_W       = real(S_br_from);
res.Qbr_Var     = imag(S_br_from);
res.Ploss_br    = Ploss_br;
res.P_slack_W   = real(S_slack);
res.Q_slack_Var = imag(S_slack);
res.P_loss_W    = sum(Ploss_br);
res.Q_loss_Var  = sum(Qloss_br);
res.iter        = iter;
res.max_dV      = max_dV;
end
