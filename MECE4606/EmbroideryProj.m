%Anson Chan ahc2184
%MECE4606
clc; clear; close all;

fileID = fopen('Embroidery.jef', 'w', 'l'); % 'l' = little-endian

%% Parameters
diameter_mm   = 40;
radius_mm     = diameter_mm / 2;
units_per_mm  = 10;            % JEF unit = 0.1 mm
radius_units  = radius_mm * units_per_mm;  % = 100 units
num_points    = 200;

%% Generate Circle Coordinates (absolute)
theta = linspace(0, 4*pi, num_points + 1);
theta = theta(1:end-1);        % drop duplicate closing point
x = round(radius_units * cos(theta),2);
y = round(radius_units * sin(theta),2);

%% Convert to Relative Stitches
dx = diff([x, x(1)]);          % close the circle
dy = diff([y, y(1)]);

% Clamp to [-127, 127] (JEF signed byte range)
dx = max(min(dx, 127), -127);
dy = max(min(dy, 127), -127);

num_stitches = length(dx);

%% Bounding Box (in JEF units, signed int32)
x_min = min(x);  x_max = max(x);
y_min = min(y);  y_max = max(y);
width  = x_max - x_min;
height = y_max - y_min;

% Center offsets (machine uses these to position the design)
cx = round((x_min + x_max) / 2);
cy = round((y_min + y_max) / 2);

%% ---- JEF HEADER (188 bytes) ----

% Offset to stitch data block (always 0x00BC = 188 for single color)
fwrite(fileID, 188,           'int32');   % bytes 0-3:   data offset

% Number of color changes (0 = 1 thread, no changes needed)
fwrite(fileID, 0,             'int32');   % bytes 4-7:   color change count

% Unknown / reserved fields (observed as 0 in reference files)
fwrite(fileID, 0,             'int32');   % bytes 8-11
fwrite(fileID, 0,             'int32');   % bytes 12-15

% Total stitch count (including end command)
fwrite(fileID, num_stitches + 1, 'int32'); % bytes 16-19

% Number of colors (1 thread)
fwrite(fileID, 1,'int32');   % bytes 20-23

% Hoop size flag: 0=small(126x110mm), 1=large(140x200mm)
fwrite(fileID, 0,'int32');   % bytes 24-27

% Unknown fields — padding to reach byte 44
fwrite(fileID, zeros(1,4),'int32');   % bytes 28-43

% Design extents relative to hoop center (int32, in 0.1mm units)
fwrite(fileID, x_min,'int32');  % bytes 44-47: left
fwrite(fileID, x_max,'int32');  % bytes 48-51: right  (some tools swap x/y)
fwrite(fileID, y_min,'int32');  % bytes 52-55: top
fwrite(fileID, y_max,'int32');  % bytes 56-59: bottom

% Repeated extents block (JEF stores bounding box twice)
fwrite(fileID, x_min,'int32');  % bytes 60-63
fwrite(fileID, x_max,'int32');  % bytes 64-67
fwrite(fileID, y_min,'int32');  % bytes 68-71
fwrite(fileID, y_max,'int32');  % bytes 72-75

% Padding to reach byte 188 (header is fixed at 188 bytes total)
header_bytes_written = 76;
padding_needed = 188 - header_bytes_written;
fwrite(fileID, zeros(1, padding_needed),'uint8');

%% ---- STITCH DATA ----
% Each stitch = 2 signed bytes: [dx, dy]
% Special commands use values outside normal range (e.g. 0x80 = flag byte)

for i = 1:num_stitches
    % Convert negative values to two's complement unsigned byte
    dx_write = mod(int16(dx(i)), 256);
    dy_write = mod(int16(dy(i)), 256);
    fwrite(fileID, uint8(dx_write),'uint8');
    fwrite(fileID, uint8(dy_write),'uint8');
end

% End-of-design command: two bytes [0x80, 0x10]
fwrite(fileID, hex2dec('80'),'uint8');
fwrite(fileID, hex2dec('10'),'uint8');

fclose(fileID);
disp('Embroidery.jef written successfully.');