%Anson Chan ahc2184
%MECE4606 - Fractal Embroidery Generator
clc; clear; close all;

%% ========================================================
%  USER PARAMETERS - Edit these variables to change output
%  ========================================================

fractal_type  = 'koch';     % Options: 'koch', 'dragon', 'hilbert', 'sierpinski'
iterations    = 4;          % Recursion depth (recommended max: koch=5, dragon=12, hilbert=5, sierpinski=6)
scale_mm      = 50;        % Design size in mm (max 177mm to fit 7x7 inch = 177.8mm hoop)
rotation_deg  = 0;          % Rotation angle in degrees (0-360)
num_stitches_target = 200;  % Approximate number of stitches (controls smoothness/density)

%% ========================================================
%  END OF USER PARAMETERS
%  ========================================================

% Validate scale fits within 7x7 inch hoop
max_size_mm = 177.8;
if scale_mm > max_size_mm
    warning('Scale %.1f mm exceeds 7x7 inch hoop (177.8 mm). Clamping to 177 mm.', scale_mm);
    scale_mm = 177;
end

units_per_mm = 10;                    % JEF unit = 0.1 mm
scale_units  = scale_mm * units_per_mm;

fprintf('Generating %s fractal (iterations=%d, scale=%dmm, rotation=%ddeg)...\n', ...
    fractal_type, iterations, scale_mm, rotation_deg);

%% Generate Fractal Coordinates (normalized to [-1, 1])
switch lower(fractal_type)

    case 'koch'
        coords_norm = koch_snowflake(iterations);

    case 'dragon'
        coords_norm = dragon_curve(iterations);

    case 'hilbert'
        coords_norm = hilbert_curve(min(iterations, 6));

    case 'sierpinski'
        coords_norm = sierpinski_triangle(min(iterations, 6));

    otherwise
        error('Unknown fractal type "%s". Choose: koch, dragon, hilbert, sierpinski.', fractal_type);
end

%% Apply Rotation
angle_rad = rotation_deg * pi / 180;
R = [cos(angle_rad), -sin(angle_rad);
     sin(angle_rad),  cos(angle_rad)];
coords_rot = (R * (coords_norm * (scale_units / 2))')';
coords = round(coords_rot);

%% Preview Plot
figure;
plot(coords(:,1), coords(:,2), 'b-', 'LineWidth', 1);
axis equal; grid on;
title(sprintf('%s Fractal - %d iterations, %dmm, %ddeg rotation', ...
    fractal_type, iterations, scale_mm, rotation_deg));
xlabel('X (0.1mm units)'); ylabel('Y (0.1mm units)');

%% Convert to Relative Stitches
dx = diff(coords(:,1));
dy = diff(coords(:,2));

% Close the shape back to start
dx(end+1) = coords(1,1) - coords(end,1);
dy(end+1) = coords(1,2) - coords(end,2);

% Clamp to JEF signed byte range [-127, 127]
%% Convert to Relative Stitches (with large-move splitting)
dx_raw = diff(coords(:,1));
dy_raw = diff(coords(:,2));

% Close the shape
dx_raw(end+1) = coords(1,1) - coords(end,1);
dy_raw(end+1) = coords(1,2) - coords(end,2);

% Split any move larger than 127 units into sub-steps
dx = [];
dy = [];
for i = 1:length(dx_raw)
    step_x = dx_raw(i);
    step_y = dy_raw(i);
    max_step = max(abs(step_x), abs(step_y));
    if max_step <= 127
        dx(end+1) = step_x;
        dy(end+1) = step_y;
    else
        % Subdivide into chunks of at most 127
        n_steps = ceil(max_step / 127);
        for s = 1:n_steps
            dx(end+1) = round(step_x / n_steps);
            dy(end+1) = round(step_y / n_steps);
        end
    end
end

num_stitches = length(dx);

%% Bounding Box (symmetric around center)
x_min = -scale_units / 2;  x_max = scale_units / 2;
y_min = -scale_units / 2;  y_max = scale_units / 2;

%% Write JEF File
filename = sprintf('Embroidery_%s_iter%d_%dmm_%ddeg.jef', ...
    fractal_type, iterations, scale_mm, rotation_deg);
fileID = fopen(filename, 'w', 'l');  % 'l' = little-endian

%% JEF Header (188 bytes fixed)
fwrite(fileID, 188,              'int32');   % Offset to stitch data
fwrite(fileID, 0,                'int32');   % Number of color changes
fwrite(fileID, 0,                'int32');   % Reserved
fwrite(fileID, 0,                'int32');   % Reserved
fwrite(fileID, num_stitches + 1, 'int32');   % Total stitch count (incl. end cmd)
fwrite(fileID, 1,                'int32');   % Number of thread colors
fwrite(fileID, 0,                'int32');   % Hoop size: 0=small (126x110mm), 1=large (140x200mm)
fwrite(fileID, zeros(1, 4),      'int32');   % Padding (bytes 28-43)

% Design extents - written twice per JEF spec
fwrite(fileID, x_min, 'int32');  % Left
fwrite(fileID, x_max, 'int32');  % Right
fwrite(fileID, y_min, 'int32');  % Top
fwrite(fileID, y_max, 'int32');  % Bottom
fwrite(fileID, x_min, 'int32');  % Left (repeated)
fwrite(fileID, x_max, 'int32');  % Right (repeated)
fwrite(fileID, y_min, 'int32');  % Top (repeated)
fwrite(fileID, y_max, 'int32');  % Bottom (repeated)

% Pad remaining header bytes to reach byte 188
header_bytes_written = 76;
fwrite(fileID, zeros(1, 188 - header_bytes_written), 'uint8');

%% Write Stitch Data (2 bytes per stitch: dx, dy as uint8 two's complement)
for i = 1:num_stitches
    fwrite(fileID, uint8(mod(int16(dx(i)), 256)), 'uint8');
    fwrite(fileID, uint8(mod(int16(dy(i)), 256)), 'uint8');
end

% End-of-design command
fwrite(fileID, hex2dec('80'), 'uint8');
fwrite(fileID, hex2dec('10'), 'uint8');

fclose(fileID);
fprintf('Done! Wrote "%s" with %d stitches.\n', filename, num_stitches);

%% ========================================================
%  FRACTAL GENERATOR FUNCTIONS

function pts = koch_snowflake(n)
    % Parametric Koch Snowflake using sin/cos
    % Starts with equilateral triangle, subdivides each edge n times
    r = 1;
    pts = [r*cos(pi/2),           r*sin(pi/2);
           r*cos(pi/2 + 2*pi/3),  r*sin(pi/2 + 2*pi/3);
           r*cos(pi/2 + 4*pi/3),  r*sin(pi/2 + 4*pi/3);
           r*cos(pi/2),           r*sin(pi/2)];
    for iter = 1:n
        new_pts = zeros(4*(size(pts,1)-1), 2);
        idx = 1;
        for i = 1:size(pts,1)-1
            p1 = pts(i,:);
            p2 = pts(i+1,:);
            d  = p2 - p1;
            q1 = p1 + d/3;
            q3 = p1 + 2*d/3;
            % Peak of the bump using sin/cos rotation by -60 degrees
            seg_angle = atan2(d(2), d(1)) - pi/3;
            seg_len   = norm(d) / 3;
            q2 = q1 + seg_len * [cos(seg_angle), sin(seg_angle)];
            new_pts(idx,:)   = p1;
            new_pts(idx+1,:) = q1;
            new_pts(idx+2,:) = q2;
            new_pts(idx+3,:) = q3;
            idx = idx + 4;
        end
        pts = [new_pts; pts(end,:)];
    end
    % Normalize to [-1, 1]
    mn = min(pts); mx = max(pts);
    span = max(mx - mn);
    pts = (pts - (mn + mx)/2) / span * 2;
end

function pts = dragon_curve(n)
    % Dragon Curve: iteratively rotate and append reversed copy
    pts = [0, 0; 1, 0];
    for iter = 1:n
        pivot    = pts(end,:);
        tail     = pts(1:end-1, :);
        tail_rev = flipud(tail);
        dx = tail_rev(:,1) - pivot(1);
        dy = tail_rev(:,2) - pivot(2);
        rotated  = [pivot(1) - dy, pivot(2) + dx];
        pts = [pts; rotated];
    end
    mn = min(pts); mx = max(pts);
    span = max(mx - mn);
    pts = (pts - (mn + mx)/2) / span * 2;
end

function pts = hilbert_curve(n)
    % Hilbert Space-Filling Curve via recursive subdivision
    pts = [];
    hilbert_rec(0, 0, 2, 0, 0, 2, n);
    mn = min(pts); mx = max(pts);
    span = max(mx - mn);
    pts = (pts - (mn + mx)/2) / span * 2;

    function hilbert_rec(x, y, xi, xj, yi, yj, depth)
        if depth <= 0
            pts(end+1, :) = [x + (xi + yi)/2, y + (xj + yj)/2];
            return;
        end
        hilbert_rec(x,              y,              yi/2, yj/2, xi/2, xj/2, depth-1);
        hilbert_rec(x+xi/2,         y+xj/2,         xi/2, xj/2, yi/2, yj/2, depth-1);
        hilbert_rec(x+xi/2+yi/2,    y+xj/2+yj/2,    xi/2, xj/2, yi/2, yj/2, depth-1);
        hilbert_rec(x+xi/2+yi,      y+xj/2+yj,     -yi/2,-yj/2,-xi/2,-xj/2, depth-1);
    end
end

function pts = sierpinski_triangle(n)
    % Sierpinski Triangle: recursive subdivision into 3 smaller triangles
    h = sqrt(3) / 2;
    % Initial triangle vertices (equilateral, using sin/cos for accuracy)
    r = 1;
    v1 = [r*cos(pi/2),           r*sin(pi/2)];
    v2 = [r*cos(pi/2 + 2*pi/3),  r*sin(pi/2 + 2*pi/3)];
    v3 = [r*cos(pi/2 + 4*pi/3),  r*sin(pi/2 + 4*pi/3)];
    tris = {[v1; v2; v3]};
    for iter = 1:n
        new_tris = {};
        for t = 1:length(tris)
            tri = tris{t};
            a = tri(1,:); b = tri(2,:); c = tri(3,:);
            ab = (a + b) / 2;
            bc = (b + c) / 2;
            ca = (c + a) / 2;
            new_tris{end+1} = [a; ab; ca];
            new_tris{end+1} = [ab; b; bc];
            new_tris{end+1} = [ca; bc; c];
        end
        tris = new_tris;
    end
    % Convert triangles to continuous path (outline each sub-triangle)
    pts = [];
    for t = 1:length(tris)
        tri = tris{t};
        pts = [pts; tri; tri(1,:)];
    end
    mn = min(pts); mx = max(pts);
    span = max(mx - mn);
    pts = (pts - (mn + mx)/2) / span * 2;
end