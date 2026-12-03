%Anson Chan ahc2184
%MECE4606
clc;clear;close all;
fileID = fopen('BoxProject.svg','w');
beginSVG='<?xml version="1.0" encoding="UTF-8" ?>\n<svg xmlns="http://www.w3.org/2000/svg" version="1.1">\n';
fprintf(fileID,beginSVG);
%Black = inside cuts
%Blue = outside cuts
%Red = engraving
%Inputs for box
x=input("What length? (Inches)");
y=input("What width? (Inches)");
z=input("What height? (Inches)");
donex=0;
doney=0;
donez=0;
while donex==0|doney==0|donez==0
    if x<=0
        x=input("Please input a real length: (Inches)");
        if x>0
            donex=1;
        end
    else
        donex=1;
    end
    if y<=0
        y=input("Please input a real width: (Inches)");
        if y>0
            doney=1;
        end
    else
        doney=1;
    end
    if z<=0
        z=input("Please input a real height: (Inches)");
        if z>0
            donez=1;
        end
    else
        donez=1;
    end
end
%To account for screw holes
x=x+0.4;
y=y+0.4;
z=z+0.4;

wall=0;
wallX=wall*0.5;
wallY=wall*0.5;

%% Left Wall
box='<rect x="%4.4fin" y="%4.4fin" width="%4.4fin" height="%4.4fin" fill="none" stroke-width="1" stroke="blue"/>\n';
fprintf(fileID,box,[wallX,wallY,y,z]);

%Screw Holes for L wall
screwHole='<circle r="0.045in" cx="%4.4fin" cy="%4.4fin" fill="none" stroke-width="1" stroke="black"/>\n';
screwX=wallX+0.2;
screwY=wallY+z/2;
fprintf(fileID,screwHole,[screwX,screwY]);
screwX=wallX+y-0.2;
screwY=wallY+z/2;
fprintf(fileID,screwHole,[screwX,screwY]);
% bottom
screwSecBot=['<rect x="%4.4fin" y="%4.4fin" width="0.09in" height="0.26in" fill="none" stroke-width="1" stroke="black"/>\n' ...
    '<rect x="%4.5fin" y="%4.5fin" width="0.1875in" height="0.065in" fill="none" stroke-width="1" stroke="black"/>\n'];
recHoleX=wallX+y/2-0.09;
recHoleY=wallY+z-0.25;
nutHoleX=recHoleX-0.04875;
nutHoleY=recHoleY+0.0925;
fprintf(fileID,screwSecBot,[recHoleX,recHoleY,nutHoleX,nutHoleY]);

%% Engrave Word
wordY=input("Do you want to write anyting?(y/n)","s");
if wordY=="y"||wordY=="Y"
    word=input("What would you like to write?","s");
    fprintf(fileID,'<text x="%4.4fin" y="%4.4fin" fill="red" >%s</text>\n',wallX+0.5,z/2,word(:));
end

%% Right Wall
wallY=wallY+z+0.1;
fprintf(fileID,box,[wallX,wallY,y,z]);

%Screw Holes for R wall
screwX=wallX+0.2;
screwY=wallY+z/2;
fprintf(fileID,screwHole,[screwX,screwY]);
screwX=wallX+y-0.2;
screwY=wallY+z/2;
fprintf(fileID,screwHole,[screwX,screwY]);

% bottom
recHoleX=wallX+y/2-0.09;
recHoleY=wallY+z-0.25;
nutHoleX=recHoleX-0.04875;
nutHoleY=recHoleY+0.0925;
fprintf(fileID,screwSecBot,[recHoleX,recHoleY,nutHoleX,nutHoleY]);

% Fractal
% po='<polyline points="%4.4fin,%4.4fin, %4.4fin,%4.4fin, %4.4fin,%4.4fin" fill="red"/>\n';
% fprintf(fileID,po,wallX+rand*0.15,wallY+rand*0.32,wallX+rand*0.25,wallY+rand*1, wallX+rand,wallY+rand*2.12);

%% Front Wall
wallY=0;
wallX=wallX+y+0.1;
fprintf(fileID,box,[wallX,wallY,x,z]);

word="Digital Manufacturing";
fprintf(fileID,'<text x="%4.4fin" y="%4.4fin" fill="red" >%s</text>\n',wallX+0.5,wallY+z/2,word(:));
% fprintf(fileID,'<image x="%4.4fin" y="%4.4fin" width="1in" height="1in" xlink:href="C:\Users\Anson\Documents\MATLAB\MECE4606\logo.jpg"/>',wallX+0.5,wallY+z/3);

screwSec=['<rect x="%4.5fin" y="%4.5fin" width="0.26in" height="0.09in" fill="none" stroke-width="1" stroke="black"/>\n' ...
    '<rect x="%4.5fin" y="%4.5fin" width="0.065in" height="0.1875in" fill="none" stroke-width="1" stroke="black"/>\n'];
% left
recHoleX=wallX;
recHoleY=wallY+z/2-.045;
nutHoleX=recHoleX+0.0925;
nutHoleY=recHoleY-0.04875;
fprintf(fileID,screwSec,[recHoleX,recHoleY,nutHoleX,nutHoleY]);

% right
recHoleX=wallX+x-0.25;
nutHoleX=recHoleX+0.0925;
fprintf(fileID,screwSec,[recHoleX,recHoleY,nutHoleX,nutHoleY]);

% bottom
recHoleX=wallX+x/2-0.09;
recHoleY=wallY+z-0.25;
nutHoleX=recHoleX-0.04875;
nutHoleY=recHoleY+0.0925;
fprintf(fileID,screwSecBot,[recHoleX,recHoleY,nutHoleX,nutHoleY]);

%% Back Wall
wallY=wallY+z+0.1;
fprintf(fileID,box,[wallX,wallY,x,z]);

% left
recHoleX=wallX;
recHoleY=wallY+z/2-.045;
nutHoleX=recHoleX+0.0925;
nutHoleY=recHoleY-0.04875;
fprintf(fileID,screwSec,[recHoleX,recHoleY,nutHoleX,nutHoleY]);

% right
recHoleX=wallX+x-0.25;
nutHoleX=recHoleX+0.0925;
fprintf(fileID,screwSec,[recHoleX,recHoleY,nutHoleX,nutHoleY]);

% bottom
recHoleX=wallX+x/2-0.09;
recHoleY=wallY+z-0.25;
nutHoleX=recHoleX-0.04875;
nutHoleY=recHoleY+0.0925;
fprintf(fileID,screwSecBot,[recHoleX,recHoleY,nutHoleX,nutHoleY]);
%% Bottom
wallX=0;
wallY=z+z+0.2;
x1=x+0.25;
y1=y+0.4;
fprintf(fileID,box,[wallX,wallY,y1,x1]);

% left
screwX=wallX+0.2;
screwY=wallY+x1/2;
fprintf(fileID,screwHole,[screwX,screwY]);

% right
screwX=wallX+y1-0.2;
screwY=wallY+x1/2;
fprintf(fileID,screwHole,[screwX,screwY]);

screwX=wallX+y1/2;
screwY=wallY+0.2;
fprintf(fileID,screwHole,[screwX,screwY]);

screwX=wallX+y1/2;
screwY=wallY+x1-0.2;
fprintf(fileID,screwHole,[screwX,screwY]);

fprintf(fileID,'</svg>');