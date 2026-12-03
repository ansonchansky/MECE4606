% =========================================================
%  Multi-Material Spirograph Flower — 8-petal open star
%  Ring 144 / Wheel 54  =>  GCD=18, petals = 144/18 = 8
%
%  PHASE 1 — T0: solid raster base (3 layers, circle-clipped)
%  PHASE 2 — T0: spirograph walls (15 layers, ~3 mm)
%  PHASE 3 — T1: raster fill ONLY in inter-petal gap regions
%  Phase 4 - Final wall
%  Tool-change sequence:
%    retract E->0 | drag 250 mm | purge line (T0) | prime line (T1)
% =========================================================

% =========================================================
%  PARAMETERS
% =========================================================

% --- Overall geometry ---
cx = 60; cy = 60;            % centre of print
base_radius   = 25;          % mm — circumradius of the spiro envelope
first_layer_Z = 5.5;        % mm — first layer Z + Plate is 0.4 mm
layer_height  = 2;         % mm

% --- Phase counts ---
num_base_layers = 1;         % solid base with T0
num_wall_layers = 1;        % spirograph walls (~3 mm)

% --- Wheel 54 / Ring 144  (8-petal open star) ---
R_ring  = 144;
r_wheel = 54;
%   Curve parameter k = r/R
k = r_wheel / R_ring;        % 0.375
%   Number of petals = R / GCD(R,r)
%   GCD(144,54)=18  =>  8 petals  (verified)
d_ratio       = 0.78;        % pen arm (0=centre, 1=wheel edge)
%   A hypotrochoid:
%     x = (R-r)*cos(t) + d*r*cos((R-r)/r * t)
%     y = (R-r)*sin(t) - d*r*sin((R-r)/r * t)
%   One full closed cycle needs t over lcm(R,r)/R full turns.
%   lcm(144,54)=432  =>  432/54 = 8 turns of the wheel
%   We parameterise over [0, 8*360] degrees so the curve closes.
spiro_turns = R_ring / gcd(R_ring,r_wheel);
spiro_pts     = 1440;        % resolution (points per closed path)

% --- Twist ---
rotation_per_layer = 0;    % degrees per wall layer

% --- Feedrates ---
fr_print  = 140;             % mm/min — normal extrusion
fr_travel = 800;             % mm/min — non-extruding moves
fr_fill   = 160;             % mm/min — T1 fill (slightly slower)
fr_change = 400;             % mm/min — drag / purge moves

% --- Extrusion ---
E_per_mm  = 0.033;           % mm of filament per mm of XY travel

% --- Fan ---
fan_speed = 200;

% --- Tool offsets ---
%   T1 nozzle is physically 25 mm to the right of T0.
%   All G-code coords for T1 are shifted by T_offset_x(2) = -25mm so the
%   carriage moves 25mm left, landing the T1 nozzle at the correct world position.
T_offset_x = [0, -21];  % manual X correction per tool (T1 nozzle is 25mm RIGHT of carriage)
T_offset_y = [0,   0];   % no Y offset

% --- Separator / purge geometry ---
drag_dist   = 250;           % mm — wipe drag length (25 cm)
sep_len     = 60;            % mm — purge & prime line length
sep_y       = cy + base_radius + 18;   % mm — behind the print

% --- Fill parameters ---
fill_spacing   = 2.5;        % mm between T1 raster lines
nozzle_width   = 0.8;        % mm — min clearance from spiro wall to place fill
spiro_cell_sz  = 2.0;        % mm — spatial grid cell for fast distance lookup
fill_Z_lift    = 0.35;        % mm above wall tops

% =========================================================
%  SPIROGRAPH HELPER
%  Returns [x_vec; y_vec] of (spiro_pts+1) closed points
%  scaled to 'radius', rotated by rot_deg, centred at (pcx,pcy)
% =========================================================
function [sx, sy] = make_spiro(pcx, pcy, radius, rot_deg, ...
                                k_val, d_val, n_turns, n_pts)
    t  = linspace(0, n_turns*360, n_pts+1);   % degrees
    Rf = 1 - k_val;                            % (R-r)/R  normalised
    sx = pcx + radius * (Rf.*cosd(t + rot_deg) ...
              + d_val*k_val.*cosd((Rf/k_val).*t + rot_deg));
    sy = pcy + radius * (Rf.*sind(t + rot_deg) ...
              - d_val*k_val.*sind((Rf/k_val).*t + rot_deg));
end

% =========================================================
%  OUTER ENVELOPE RADIUS
%  For each angle, returns the maximum radius the spiro
%  curve reaches. Points beyond this are outside all walls.
%  bx/by must be the full spiro boundary (absolute coords).
% =========================================================
function env_r = envelope_radius(angle_deg, bx, by, pcx, pcy)
    dx = bx - pcx;
    dy = by - pcy;
    r  = sqrt(dx.^2 + dy.^2);
    a  = mod(atan2d(dy, dx), 360);
    % Find points within ±2 degrees of query angle
    diff_a = mod(a - angle_deg + 180, 360) - 180;
    nearby = r(abs(diff_a) < 2.5);
    if isempty(nearby)
        env_r = 0;
    else
        env_r = max(nearby);
    end
end

% =========================================================
%  DISTANCE-TO-SPIROGRAPH  (vectorised)
%  Returns minimum distance from each query point to the
%  nearest point on the spiro boundary polyline.
%  Uses a spatial grid for O(1) average lookup per query point.
% =========================================================
function dists = dist_to_spiro(qx, qy, bx, by, cell_size)
    % Build spatial hash grid over the spiro boundary
    grid_origin_x = min(bx) - cell_size;
    grid_origin_y = min(by) - cell_size;
    n_pts = numel(bx);
    grid = containers.Map('KeyType','char','ValueType','any');
    for i = 1:n_pts
        gx = floor((bx(i) - grid_origin_x) / cell_size);
        gy = floor((by(i) - grid_origin_y) / cell_size);
        key = sprintf('%d_%d', gx, gy);
        if isKey(grid, key)
            grid(key) = [grid(key), i];
        else
            grid(key) = i;
        end
    end

    dists = zeros(size(qx));
    for qi = 1:numel(qx)
        gx = floor((qx(qi) - grid_origin_x) / cell_size);
        gy = floor((qy(qi) - grid_origin_y) / cell_size);
        min_d2 = inf;
        for dx = -2:2
            for dy = -2:2
                key = sprintf('%d_%d', gx+dx, gy+dy);
                if isKey(grid, key)
                    idxs = grid(key);
                    for ii = 1:numel(idxs)
                        idx = idxs(ii);
                        d2 = (bx(idx)-qx(qi))^2 + (by(idx)-qy(qi))^2;
                        if d2 < min_d2, min_d2 = d2; end
                    end
                end
            end
        end
        dists(qi) = sqrt(min_d2);
    end
end

% =========================================================
%  OPEN OUTPUT FILE
% =========================================================
fname = 'spirograph_flower.gcode';
fid   = fopen(fname, 'w');
if fid == -1,  error('Cannot open file: %s', fname);  end

fprintf(fid, '; ================================================\n');
fprintf(fid, '; Multi-Material Spirograph Flower\n');
fprintf(fid, '; Ring %d / Wheel %d  =>  8-petal open star\n', R_ring, r_wheel);
fprintf(fid, '; T0: base raster + spirograph walls\n');
fprintf(fid, '; T1: inter-petal gap fill (above wall tops)\n');
fprintf(fid, '; ================================================\n\n');

fprintf(fid, 'G21\nG90\nM82\n');
fprintf(fid, 'M106 S%d\n', fan_speed);
fprintf(fid, 'G28\n');
fprintf(fid, 'T0\nG92 E0\n\n');

% Per-tool E accumulators (T0=idx1, T1=idx2)
E = [2.2, 2.2];
active = 1;   % 1-indexed

% =========================================================
%  LOCAL PRINT-MOVE HELPER  (writes G1 line, returns new E)
% =========================================================
% Used as: E(t) = pmove(fid, x1,y1, x2,y2, E(t), E_per_mm, fr)
% (We define this as a plain subfunction at the bottom.)

% =========================================================
%  PHASE 1 — T0 RASTER BASE
% =========================================================
fprintf(fid, '\n; ======== PHASE 1 — T0 Raster Base ========\n');
fprintf(fid, 'G1 Z%.3f F%d\n', first_layer_Z, fr_travel);

for bl = 1:num_base_layers
    Z = first_layer_Z + (bl-1)*layer_height;
    fprintf(fid, '\n; -- Base layer %d  Z=%.3f --\n', bl, Z);
    fprintf(fid, 'G1 Z%.3f F%d\n', Z, fr_travel);

    yy  = -base_radius : fill_spacing : base_radius;
    dir = 1;
    for yi = 1:numel(yy)
        yv = yy(yi);
        if abs(yv) > base_radius, dir=-dir; continue; end
        hw = sqrt(base_radius^2 - yv^2);
        if dir == 1,  xa = -hw;  xb =  hw;
        else,         xa =  hw;  xb = -hw;  end
        fprintf(fid, 'G1 X%.4f Y%.4f F%d\n', xa+cx, yv+cy, fr_travel);
        E(1) = pmove(fid, xa+cx,yv+cy, xb+cx,yv+cy, E(1), E_per_mm, fr_print);
        dir  = -dir;
    end
end

% =========================================================
%  PHASE 2 — T0 SPIROGRAPH WALLS
% =========================================================
fprintf(fid, '\n; ======== PHASE 2 — T0 Spirograph Walls ========\n');

wall_top_Z = first_layer_Z + (num_base_layers + num_wall_layers - 1)*layer_height;

for wl = 1:num_wall_layers
    Z     = first_layer_Z + (num_base_layers + wl - 1)*layer_height;
    angle = (wl - 1) * rotation_per_layer;
    fprintf(fid, '\n; -- Wall layer %d  Z=%.3f  rot=%.1f deg --\n', wl, Z, angle);
    fprintf(fid, 'G1 Z%.3f F%d\n', Z, fr_travel);

    % Print at 95% of base_radius so walls sit inside the base footprint
    [sx, sy] = make_spiro(cx, cy, base_radius*0.95, angle, ...
                          k, d_ratio, spiro_turns, spiro_pts);

    % Travel to first vertex
    fprintf(fid, 'G1 X%.4f Y%.4f F%d\n', sx(1), sy(1), fr_travel);

    % Print the full closed spirograph curve
    for seg = 2:numel(sx)
        E(1) = pmove(fid, sx(seg-1),sy(seg-1), sx(seg),sy(seg), ...
                     E(1), E_per_mm, fr_print);
    end
end

% =========================================================
%  TOOL CHANGE  T0 -> T1
% =========================================================
fill_Z = wall_top_Z + fill_Z_lift;
fprintf(fid, '\n; ======== TOOL CHANGE  T0 -> T1 ========\n');

% 2. Lift nozzle
fprintf(fid, 'G1 Z%.3f F%d  ; lift before drag\n', fill_Z + 0.5, fr_travel);

% Purge line anchored at cx so it is always relative to the print centre.
% Both the drag and the purge/prime lines use absolute machine coords
% built from cx so the firmware never loses its position reference.
purge_x1 = cx - sep_len/2;          % left end of purge zone (absolute)
purge_x2 = cx + sep_len/2;          % right end of purge zone (absolute)

% 3. Drag 250 mm in +X  (wipes the nozzle — T0 frame, no offset needed)
fprintf(fid, 'G1 X%.4f Y%.4f F%d   ; drag start\n', purge_x1, sep_y, fr_change);
fprintf(fid, 'G1 X%.4f Y%.4f F%d   ; drag 25 cm\n', purge_x1 + drag_dist, sep_y, fr_change);

% 4. Purge line with T0 (deposits remaining T0 ooze well away from print)
fprintf(fid, 'G1 Z%.3f F%d\n', fill_Z, fr_travel);
fprintf(fid, 'G1 X%.4f Y%.4f F%d\n', purge_x1, sep_y, fr_change);
E_tmp = 0;
E_tmp = pmove(fid, purge_x1, sep_y, purge_x2, sep_y, E_tmp, E_per_mm, fr_print);
% (E_tmp is local — T0 is about to be deactivated)

% 5. Switch tool
fprintf(fid, 'G1 Z%.3f F%d   ; lift before T1\n', fill_Z + 0.5, fr_travel);
fprintf(fid, 'T1\n');
fprintf(fid, 'G92 E%.5f   ; restore T1 E\n', E(2));

% 6. Prime line with T1 — apply manual T_offset_x(2) so T1 nozzle lands
%    at the same world X as the T0 purge line. Y +8mm to sit beside it.
fprintf(fid, 'G1 Z%.3f F%d\n', fill_Z, fr_travel);
py_prime = sep_y + 8;
fprintf(fid, 'G1 X%.4f Y%.4f F%d\n', purge_x1 + T_offset_x(2), py_prime + T_offset_y(2), fr_change);
E(2) = pmove(fid, purge_x1 + T_offset_x(2), py_prime + T_offset_y(2), ...
             purge_x2 + T_offset_x(2), py_prime + T_offset_y(2), E(2), E_per_mm, fr_print);

% 7. Return to print Z
fprintf(fid, 'G1 Z%.3f F%d\n', fill_Z, fr_travel);
active = 2;
ox = T_offset_x(2);   % -25mm: command X-25 so T1 nozzle lands at world X
oy = T_offset_y(2);

% =========================================================
%  PHASE 3 — T1 INTER-PETAL FILL
%
%  Strategy:
%    Build a fine grid of candidate raster-line endpoints.
%    Use the spirograph boundary (no rotation = layer 1 pose)
%    as a reference polygon.
%    A grid point that is OUTSIDE the spiro curve but INSIDE
%    the outer bounding circle is in an inter-petal gap.
%    Only emit G1 moves to those points.
% =========================================================
fprintf(fid, '\n; ======== PHASE 3 — T1 Inter-Petal Fill ========\n');
fprintf(fid, 'G1 Z%.3f F%d\n', fill_Z, fr_travel);

% Reference boundary — use same scale/rotation as wall layer 1 (angle=0)
[bx, by] = make_spiro(cx, cy, base_radius*0.95, 0, ...
                      k, d_ratio, spiro_turns, spiro_pts);

% Pre-build the spatial grid ONCE before the raster loop (passed to dist_to_spiro)
fprintf('Computing fill mask (distance to spirograph walls)...\n');

% Build raster grid clipped to bounding circle
yy  = -base_radius : fill_spacing : base_radius;
dir = 1;
prev_printed = false;

for yi = 1:numel(yy)
    yv = yy(yi);
    if abs(yv) > base_radius, dir=-dir; continue; end
    hw = sqrt(base_radius^2 - yv^2);

    % Sample x positions along this raster line (world coords)
    xx_local = -hw : fill_spacing*0.5 : hw;
    if isempty(xx_local), dir=-dir; continue; end

    % Flip order each row (boustrophedon)
    if dir == -1,  xx_local = fliplr(xx_local);  end

    % World-coordinate query points for this row
    qx = xx_local + cx;
    qy = repmat(yv + cy, size(xx_local));

    % Classify: a fill point is valid if it is:
    %   (a) inside the spiro OUTER ENVELOPE at this angle — i.e. enclosed by walls, AND
    %   (b) further than nozzle_width from the nearest wall point (not on a wall)
    % Using the outer envelope (not bounding circle) prevents filling outside the walls.
    % Using dist_to_wall prevents printing directly on top of a wall line.
    in_circle = (xx_local.^2 + yv^2) <= base_radius^2;
    dists     = dist_to_spiro(qx, qy, bx, by, spiro_cell_sz);
    dist_ok   = dists > nozzle_width;

    % Check each sample against the outer envelope
    in_envelope = false(size(xx_local));
    for xi_env = 1:numel(xx_local)
        if ~in_circle(xi_env), continue; end
        dx_e = xx_local(xi_env);   % local X relative to cx
        dy_e = yv;                 % local Y relative to cy
        r_e  = sqrt(dx_e^2 + dy_e^2);
        if r_e < 0.5
            in_envelope(xi_env) = true;  % centre is always enclosed
            continue;
        end
        ang_e   = mod(atan2d(dy_e, dx_e), 360);
        env_r_e = envelope_radius(ang_e, bx, by, cx, cy);
        in_envelope(xi_env) = r_e < (env_r_e - nozzle_width);
    end

    is_gap = in_envelope & dist_ok;

    % Emit G1 only for gap segments (consecutive gap points)
    % Track T1 commanded coordinates (world + ox/oy manual offset).
    seg_started   = false;
    abs_seg_start = 0;   % absolute X where this gap segment begins
    abs_seg_prev  = 0;   % absolute X of the last gap sample printed
    abs_y         = yv + cy + oy;    % T1 commanded Y (world + manual offset)

    for xi = 1:numel(xx_local)
        xv     = xx_local(xi);
        abs_xv = xv + cx + ox;       % T1 commanded X (world + manual offset)

        if is_gap(xi)
            if ~seg_started
                % Travel to the first gap sample in this segment
                fprintf(fid, 'G1 X%.4f Y%.4f F%d\n', abs_xv, abs_y, fr_travel);
                abs_seg_start = abs_xv;
                seg_started   = true;
            end
            abs_seg_prev = abs_xv;
            prev_printed = true;
        else
            if seg_started
                % End of gap segment — extrude from start to last gap sample
                if abs_seg_prev ~= abs_seg_start
                    E(2) = pmove(fid, abs_seg_start, abs_y, ...
                                      abs_seg_prev,  abs_y, ...
                                      E(2), E_per_mm, fr_fill);
                end
                seg_started = false;
            end
        end
    end
    % Close any segment still open at the end of the row
    if seg_started && abs_seg_prev ~= abs_seg_start
        E(2) = pmove(fid, abs_seg_start, abs_y, ...
                          abs_seg_prev,  abs_y, ...
                          E(2), E_per_mm, fr_fill);
    end

    dir = -dir;
end



% Last wall
fprintf(fid, 'T0\n');
phase4_Z = fill_Z + layer_height;
fprintf(fid, 'G1 Z%.3f F%d  ; lift\n', phase4_Z + 0.5, fr_travel);
 
% 3. Drag 250 mm in +X
fprintf(fid, 'G1 X%.4f Y%.4f F%d   ; drag start\n', purge_x1 + T_offset_x(2), sep_y + T_offset_y(2), fr_change);
fprintf(fid, 'G1 X%.4f Y%.4f F%d   ; drag 25 cm\n', purge_x1 + T_offset_x(2) + drag_dist, sep_y + T_offset_y(2), fr_change);
 
% 4. Purge line with T1
fprintf(fid, 'G1 Z%.3f F%d\n', phase4_Z, fr_travel);
fprintf(fid, 'G1 X%.4f Y%.4f F%d\n', purge_x1 + T_offset_x(2), sep_y + 16 + T_offset_y(2), fr_change);
E_tmp2 = 0;
E_tmp2 = pmove(fid, purge_x1 + T_offset_x(2), sep_y + 16 + T_offset_y(2), ...
                    purge_x2 + T_offset_x(2), sep_y + 16 + T_offset_y(2), E_tmp2, E_per_mm, fr_print);

fprintf(fid, '\n; ======== PHASE 4 — T0 Spirograph Cap Layer ========\n');
fprintf(fid, 'G1 Z%.3f F%d\n', phase4_Z, fr_travel);
 
% Use angle=0 (no twist) to match the wall layers printed at rotation_per_layer=0
[sx4, sy4] = make_spiro(cx, cy, base_radius*0.95, 0, k, d_ratio, spiro_turns, spiro_pts);
 
% Travel to first vertex
fprintf(fid, 'G1 X%.4f Y%.4f F%d   ; travel to spiro start\n', sx4(1), sy4(1), fr_travel);
 
% Print the full closed spirograph curve
for seg = 2:numel(sx4)
    E(1) = pmove(fid, sx4(seg-1), sy4(seg-1), sx4(seg), sy4(seg), E(1), E_per_mm, fr_print);
end


% =========================================================
%  FOOTER
% =========================================================
fprintf(fid, '\n; ======== Print complete ========\n');
fprintf(fid, 'G92 E%.5f\n', E(active));
fprintf(fid, 'G1 E0 F%d   ; final retract\n', fr_print);
fprintf(fid, 'M106 S0     ; fan off\n');
fprintf(fid, 'G1 Z%.3f F%d ; lift\n', fill_Z + 12, fr_travel);
fprintf(fid, 'G28 X Y     ; home XY\n');
fprintf(fid, 'M84         ; steppers off\n');

fclose(fid);
fprintf('Done!  Written to:  %s\n', fname);

% =========================================================
%  SUBFUNCTION: print move + E update
% =========================================================
function E_new = pmove(fid, x1, y1, x2, y2, E_in, epm, fr)
    dist  = sqrt((x2-x1)^2 + (y2-y1)^2);
    E_new = E_in + dist * epm;
    fprintf(fid, 'G1 X%.4f Y%.4f E%.5f F%d\n', x2, y2, E_new, fr);
end