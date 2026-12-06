%% CE 7405_Fahmida Mukarroma
function PipeFrameAdvanced(mode)
%PIPEFRAMEADVANCED  Advanced single-file version of the braced pipe frame tool.
%   PipeFrameAdvanced            - open the GUI

%   Matrix-based analysis and stiffness improvement of a pipe
%   frame with diagonal bracing.
%
%   Every input/assumption is editable on the left: geometry, material
%   (or a standard grade preset), pipe sizes (or ASME B36.10M presets),
%   brace layout / connection / position, support type at every joint,
%   rigid or spring supports, buckling length factor, load, drift limit.
%   The "Inputs & assumptions" tab lists each value, its default and the
%   basis of the default.  Inputs can be reset, saved and loaded (.mat).
%   Requires MATLAB R2020b or newer.
%
%   ADVANCED EXTENSION (after the proposal meeting):
%     - distributed member loads (UDL in global X/Y or local direction),
%       self-weight of the pipe + its contents (gas / oil / water)
%     - dynamic analysis: consistent mass matrix, natural frequencies and
%       mode shapes, Newmark time history (vehicle impact pulse, blast,
%       step, harmonic, synthetic earthquake), Rayleigh damping, DAF
%     - Structure editor: any structure (node / member tables) and
%       generators for portal frames, multi-bay pipe racks, pipe bridge
%       trusses and T-supports, any number of DOFs
%     - Validation tab: closed-form benchmarks, the hand calculation and a
%       third-party (OpenSees) comparison
%     - Export of the model to OpenSees (.py) and an OpenSees tab that runs it
%
%   PipeFrameAdvanced('validate')  - run the validation suite in the Command Window
%   PipeFrameAdvanced('selftest')  - validation + example OpenSees scripts and
%                               comparisons in the subfolder 'exports'

if nargin > 0 && strcmpi(mode,'report')
    pf_hand_calculation();
    return
end
if nargin > 0 && strcmpi(mode,'validate')
    T = pf_validation_suite();
    pf_print_validation(T);
    return
end
if nargin > 0 && strcmpi(mode,'selftest')
    pf_selftest();
    return
end
if nargin > 0 && strcmpi(mode,'videos')
    pf_export_videos(fullfile(fileparts(mfilename('fullpath')),'app_figures'));
    return
end
if nargin > 0 && strcmpi(mode,'examplevideos')
    pf_export_example_videos(fullfile(fileparts(mfilename('fullpath')),'app_figures'));
    return
end
if nargin > 0 && strcmpi(mode,'figures')
    pf_export_figures(fullfile(fileparts(mfilename('fullpath')),'app_figures'));
    return
end
if nargin > 0 && strcmpi(mode,'handdata')
    pf_handdata(fullfile(fileparts(mfilename('fullpath')),'exports','handcalc_data.json'));
    return
end

p0 = pf_default_params();
% the window opens with an example distributed load on the pipe beam CD so
% that the member load is visible on the frame (set w = 0 for the
% hand-calculation case with only P = 100 kN at C)
p0.memLoadTable = {'CD','Global Y',-10};
[pipes,mats] = pf_presets();
model = [];  res = [];
nodeNames = {'A','B','C','D','E','F'};
supItems  = {'Fixed','Free'};

fig = uifigure('Name','Pipe Frame Analyzer - ADVANCED (distributed loads, dynamics, any structure, validation, OpenSees)', ...
    'Position',[40 40 1460 880]);
mainG = uigridlayout(fig,[1 2]);
mainG.ColumnWidth = {380,'1x'};

%% input panel
pnl = uipanel(mainG,'Title','Inputs (all assumed values can be changed)');
pnl.Layout.Row = 1;  pnl.Layout.Column = 1;
gIn = uigridlayout(pnl,[90 2]);
gIn.ColumnWidth = {'1.3x','1x'};
gIn.RowSpacing  = 3;
gIn.Scrollable  = 'on';
row = 0;
h = struct();

row = row + 1;
h.auto = uicheckbox(gIn,'Text','Re-run automatically when an input changes','Value',true);
h.auto.Layout.Row = row;  h.auto.Layout.Column = [1 2];

addHeader('NEW ANALYSES (advanced) - click to open');
row = row + 1;
bt = uibutton(gIn,'Text','Dynamic analysis','ButtonPushedFcn',@(~,~)goTab('dyn'), 'BackgroundColor',[0.85 0.2 0.1],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = row;  bt.Layout.Column = 1;
bt = uibutton(gIn,'Text','Structure editor','ButtonPushedFcn',@(~,~)goTab('se'), 'BackgroundColor',[0.85 0.2 0.1],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = row;  bt.Layout.Column = 2;
row = row + 1;
bt = uibutton(gIn,'Text','Validation','ButtonPushedFcn',@(~,~)goTab('val'), 'BackgroundColor',[0.85 0.2 0.1],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = row;  bt.Layout.Column = 1;
bt = uibutton(gIn,'Text','Moment diagram (UDL)','ButtonPushedFcn',@(~,~)goTab('bmd'), 'BackgroundColor',[0.85 0.2 0.1],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = row;  bt.Layout.Column = 2;
row = row + 1;
bt = uibutton(gIn,'Text','OpenSees (run + compare)','ButtonPushedFcn',@(~,~)goTab('os'), 'BackgroundColor',[0.85 0.2 0.1],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = row;  bt.Layout.Column = 1;
bt = uibutton(gIn,'Text','Spring supports','ButtonPushedFcn',@(~,~)goTab('spr'), 'BackgroundColor',[0.85 0.2 0.1],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = row;  bt.Layout.Column = 2;

addHeader('Structure');
h.struct = addDrop('Structure to analyse',{'Braced pipe frame (sketch)','Custom (Structure editor tab)'}, ...
    p0.structure);

addHeader('Geometry (m)');
h.H = addNum('Column height H',p0.H);
h.a = addNum('Bay A-B',p0.a);
h.b = addNum('Portal span C-D',p0.b);
h.c = addNum('Bay E-F',p0.c);

addHeader('Material');
h.mat = addDrop('Grade preset',[{'Custom'}, mats(:,1).'],p0.material,@materialPreset);
h.E   = addNum('E (GPa)',p0.E/1e6,@()fieldEdited('mat'));
h.fy  = addNum('Yield strength fy (MPa)',p0.fy/1e3,@()fieldEdited('mat'));
h.rho = addNum('Density (kg/m^3)',p0.rho,@()fieldEdited('mat'));

addHeader('Main pipe  (frame members, rigid joints)');
h.mPipe = addDrop('Size preset',[{'Custom'}, pipes(:,1).'],p0.mainPipe,@()pipePreset('m'));
h.mDo   = addNum('Outer diameter Do (mm)',p0.mainDo*1e3,@()fieldEdited('mPipe'));
h.mT    = addNum('Wall thickness t (mm)',p0.mainT*1e3,@()fieldEdited('mPipe'));

addHeader('Brace pipe  (diagonals)');
h.bPipe = addDrop('Size preset',[{'Custom'}, pipes(:,1).'],p0.bracePipe,@()pipePreset('b'));
h.bDo   = addNum('Outer diameter Do (mm)',p0.braceDo*1e3,@()fieldEdited('bPipe'));
h.bT    = addNum('Wall thickness t (mm)',p0.braceT*1e3,@()fieldEdited('bPipe'));
h.Kb    = addNum('Buckling length factor K',p0.Kbuck);

addHeader('Bracing layout');
[h.cbAC,h.cbBD] = addChecks('AC','BD',p0.braces(1:2));
[h.cbCE,h.cbDF] = addChecks('CE','DF',p0.braces(3:4));
h.bType = addDrop('Brace connection',{'Pinned','Rigid'},p0.braceType);
row = row + 1;
h.endFrame = uicheckbox(gIn,'Text','AC and DF as rigid pipe members (main pipe)', ...
    'Value',p0.endDiagFrame,'ValueChangedFcn',@(~,~)onChange());
h.endFrame.Layout.Row = row;  h.endFrame.Layout.Column = [1 2];
row = row + 1;
h.memBE = uicheckbox(gIn,'Text','Bottom member BE (rigid pipe)', ...
    'Value',p0.memberBE,'ValueChangedFcn',@(~,~)onChange());
h.memBE.Layout.Row = row;  h.memBE.Layout.Column = [1 2];

addHeader('Supports');
for jn = 1:6
    h.sup(jn) = addDrop(['Joint ' nodeNames{jn}],supItems,p0.supTypes{jn});
end
h.supMode = addDrop('Support model',{'Rigid','Flexible (springs)'},p0.supportMode);
h.ks      = addNum('Spring k, translation (kN/m)',p0.ks);
h.kth     = addNum('Spring k, rotation (kNm/rad)',p0.kth);

addHeader('Joint loads  (edit cells: joint, Fx, Fy, M)');
row = row + 1;
h.loadTbl = uitable(gIn,'Data',loadCell(p0.loadTable,nodeNames), ...
    'ColumnName',{'Joint','Fx (kN)','Fy (kN)','M (kNm)'},'RowName',{}, ...
    'ColumnEditable',true,'ColumnFormat',{nodeNames,'numeric','numeric','numeric'}, ...
    'CellEditCallback',@(~,~)onChange());
h.loadTbl.Layout.Row = row;  h.loadTbl.Layout.Column = [1 2];
loadRow = row;
row = row + 1;
bt = uibutton(gIn,'Text','+ Add load','ButtonPushedFcn',@(~,~)addLoadRow());
bt.Layout.Row = row;  bt.Layout.Column = 1;
bt = uibutton(gIn,'Text','- Remove last load','ButtonPushedFcn',@(~,~)removeLoadRow());
bt.Layout.Row = row;  bt.Layout.Column = 2;

addHeader('Distributed member loads  (w in kN/m, down = -)');
row = row + 1;
h.mloadTbl = uitable(gIn,'Data',p0.memLoadTable, ...
    'ColumnName',{'Member','Direction','w (kN/m)'},'RowName',{}, ...
    'ColumnEditable',true,'ColumnFormat',{'char',pf_load_dirs(),'numeric'}, ...
    'CellEditCallback',@(~,~)onChange());
h.mloadTbl.Layout.Row = row;  h.mloadTbl.Layout.Column = [1 2];
mloadRow = row;
row = row + 1;
bt = uibutton(gIn,'Text','+ Add member load','ButtonPushedFcn',@(~,~)addMLoadRow());
bt.Layout.Row = row;  bt.Layout.Column = 1;
bt = uibutton(gIn,'Text','- Remove last','ButtonPushedFcn',@(~,~)removeMLoadRow());
bt.Layout.Row = row;  bt.Layout.Column = 2;
row = row + 1;
h.selfW = uicheckbox(gIn,'Text','Include self-weight of pipes (+ contents)', ...
    'Value',p0.selfWeight,'ValueChangedFcn',@(~,~)onChange());
h.selfW.Layout.Row = row;  h.selfW.Layout.Column = [1 2];
h.content = addDrop('Pipe contents (main pipes)',pf_contents(),p0.content);

addHeader('Display / checks');
h.scale = addNum('Deformation scale (0 = auto)',0);
h.dLim  = addNum('Drift limit  H /',p0.driftLimit);

addButton('Run analysis',@runAnalysis,[0.10 0.50 0.20]);
addButton('Compare bracing configurations',@runComparison,[0.15 0.35 0.70]);
addButton('Run parametric sweep',@runSweep,[0.55 0.30 0.65]);
row = row + 1;
bt = uibutton(gIn,'Text','Reset defaults','ButtonPushedFcn',@(~,~)resetDefaults());
bt.Layout.Row = row;  bt.Layout.Column = 1;
bt = uibutton(gIn,'Text','Export report','ButtonPushedFcn',@(~,~)exportReport());
bt.Layout.Row = row;  bt.Layout.Column = 2;
row = row + 1;
bt = uibutton(gIn,'Text','Export OpenSees (.py)...','ButtonPushedFcn',@(~,~)exportOpenSees(), ...
    'BackgroundColor',[0.75 0.35 0.05],'FontColor',[1 1 1]);
bt.Layout.Row = row;  bt.Layout.Column = [1 2];
row = row + 1;
bt = uibutton(gIn,'Text','Save inputs...','ButtonPushedFcn',@(~,~)saveInputs());
bt.Layout.Row = row;  bt.Layout.Column = 1;
bt = uibutton(gIn,'Text','Load inputs...','ButtonPushedFcn',@(~,~)loadInputs());
bt.Layout.Row = row;  bt.Layout.Column = 2;
row = row + 1;
h.status = uilabel(gIn,'Text','Ready.','WordWrap','on','FontColor',[0 0.35 0]);
h.status.Layout.Row = [row row+1];  h.status.Layout.Column = [1 2];
row = row + 1;
gIn.RowHeight = repmat({24},1,row);
gIn.RowHeight{loadRow} = 115;
gIn.RowHeight{mloadRow} = 95;

%%  result tabs
tg = uitabgroup(mainG);
tg.Layout.Row = 1;  tg.Layout.Column = 2;

% 1 frame & loads
t1 = uitab(tg,'Title','Frame & loads');
g1 = uigridlayout(t1,[2 1]);  g1.RowHeight = {'1x',150};
ax1 = uiaxes(g1);
h.summary = uitextarea(g1,'Editable','off','FontName','Consolas','FontSize',12);

% 2 deformed shape and force diagrams
tD = uitab(tg,'Title','Deformed shape & diagrams');
gD = uigridlayout(tD,[2 1]);  gD.RowHeight = {30,'1x'};
gDa = uigridlayout(gD,[1 5]);  gDa.Padding = [0 0 0 0];
gDa.ColumnWidth = {45,200,130,90,'1x'};
uilabel(gDa,'Text','Show:');
h.diagSel = uidropdown(gDa,'Items',{'Deformed shape','Axial force N','Shear force V','Bending moment M'}, ...
    'ValueChangedFcn',@(~,~)drawDiagram());
uilabel(gDa,'Text','Plot scale (0 = auto):','HorizontalAlignment','right');
h.dScale = uieditfield(gDa,'numeric','Value',0,'ValueChangedFcn',@(~,~)drawDiagram());
h.dInfo = uilabel(gDa,'Text','');
axD = uiaxes(gD);

% 2b shear force and bending moment diagrams
tSM = uitab(tg,'Title','Shear & moment diagrams');
gSM = uigridlayout(tSM,[3 2]);  gSM.RowHeight = {30,'1x','1x'};  gSM.ColumnWidth = {'1.6x','1x'};
gSMa = uigridlayout(gSM,[1 3]);  gSMa.Layout.Row = 1;  gSMa.Layout.Column = [1 2];
gSMa.Padding = [0 0 0 0];  gSMa.ColumnWidth = {60,120,'1x'};
uilabel(gSMa,'Text','Member:');
h.smMem = uidropdown(gSMa,'Items',{'-'},'ValueChangedFcn',@(~,~)drawSM());
h.smInfo = uilabel(gSMa,'Text','','FontWeight','bold');
axSFD = uiaxes(gSM);  axSFD.Layout.Row = 2;  axSFD.Layout.Column = 1;
axBMD = uiaxes(gSM);  axBMD.Layout.Row = 3;  axBMD.Layout.Column = 1;
axMV  = uiaxes(gSM);  axMV.Layout.Row  = 2;  axMV.Layout.Column  = 2;
axMM  = uiaxes(gSM);  axMM.Layout.Row  = 3;  axMM.Layout.Column  = 2;

% 3 load application (animation)
tL = uitab(tg,'Title','Load application');
gL = uigridlayout(tL,[3 2]);  gL.RowHeight = {40,'1x',70};  gL.ColumnWidth = {'1.8x','1x'};
gLa = uigridlayout(gL,[1 7]);  gLa.Layout.Row = 1;  gLa.Layout.Column = [1 2];
gLa.Padding = [0 0 0 0];  gLa.ColumnWidth = {95,'1x',90,75,60,80,90};
uilabel(gLa,'Text','Load factor:');
h.lfSlider = uislider(gLa,'Limits',[0 1],'Value',1,'MajorTicks',[], ...
    'ValueChangingFcn',@(~,ev)drawLoadStep(ev.Value),'ValueChangedFcn',@(s,~)drawLoadStep(s.Value));
h.lfLbl = uilabel(gLa,'Text','= 1.00','FontWeight','bold');
uilabel(gLa,'Text','Max factor:','HorizontalAlignment','right');
h.lfMax = uieditfield(gLa,'numeric','Value',1,'Limits',[0.01 100], ...
    'ValueChangedFcn',@(~,~)setLoadMax());
h.play = uibutton(gLa,'Text','Play','ButtonPushedFcn',@(~,~)playLoad(), ...
    'BackgroundColor',[0.1 0.5 0.2],'FontColor',[1 1 1],'FontWeight','bold');
h.speed = uidropdown(gLa,'Items',{'Slow','Normal','Fast'},'Value','Normal');
axL = uiaxes(gL);  axL.Layout.Row = 2;  axL.Layout.Column = 1;
axP = uiaxes(gL);  axP.Layout.Row = 2;  axP.Layout.Column = 2;
h.lInfo = uitextarea(gL,'Editable','off','FontName','Consolas');
h.lInfo.Layout.Row = 3;  h.lInfo.Layout.Column = [1 2];

% 4 3-D deformation
t3d = uitab(tg,'Title','3D deformation');
g3d = uigridlayout(t3d,[1 2]);  g3d.ColumnWidth = {270,'1x'};
g3i = uigridlayout(g3d,[24 2]);  g3i.ColumnWidth = {'1.4x','1x'};
g3i.RowSpacing = 3;  g3i.Scrollable = 'on';
r3 = 0;
add3Header('3-D model: two frames, Z = 0 and Z = W');
h.W3     = add3Num('Frame spacing W (m)',p0.W3);
h.ties3  = add3Check('Ties C-C'' and D-D''',p0.ties3);
h.plan3  = add3Check('Roof plan braces C-D'', D-C''',p0.planBrace3);
h.side3  = add3Check('End-plane braces B-C'', E-D''',p0.sideBrace3);
h.both3  = add3Check('In-plane loads on both frames',p0.loadBoth3);
add3Header('Out-of-plane (vehicle) load');
r3 = r3 + 1;
lb = uilabel(g3i,'Text','Loaded joint (front)');  lb.Layout.Row = r3;  lb.Layout.Column = 1;
h.FzN3 = uidropdown(g3i,'Items',nodeNames,'Value',nodeNames{p0.FzNode3},'ValueChangedFcn',@(~,~)on3DChange());
h.FzN3.Layout.Row = r3;  h.FzN3.Layout.Column = 2;
h.Fz3 = add3Num('Fz (kN)',p0.Fz3);
add3Header('Material / display');
h.nu  = add3Num('Poisson ratio nu',p0.nu);
h.sc3 = add3Num('Deform. scale (0 = auto)',0);
h.lf3 = add3Num('Load factor',1);
r3 = r3 + 1;
bt = uibutton(g3i,'Text','Run 3-D analysis','ButtonPushedFcn',@(~,~)run3D(), ...
    'BackgroundColor',[0.1 0.5 0.2],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = r3;  bt.Layout.Column = [1 2];
r3 = r3 + 1;
bt = uibutton(g3i,'Text','Animate 3-D loading','ButtonPushedFcn',@(~,~)animate3D());
bt.Layout.Row = r3;  bt.Layout.Column = [1 2];
r3 = r3 + 1;
h.txt3 = uitextarea(g3i,'Editable','off','FontName','Consolas','FontSize',10);
h.txt3.Layout.Row = [r3 r3+9];  h.txt3.Layout.Column = [1 2];
r3 = r3 + 9;
g3i.RowHeight = repmat({24},1,r3);
ax3 = uiaxes(g3d);
m3 = [];  res3 = [];

% 4b dynamic analysis -------------------------------------------------------
tDy = uitab(tg,'Title',[char(9733) ' Dynamic analysis']);
gDy = uigridlayout(tDy,[1 2]);  gDy.ColumnWidth = {300,'1x'};
gDi = uigridlayout(gDy,[60 2]);  gDi.ColumnWidth = {'1.35x','1x'};
gDi.RowSpacing = 3;  gDi.Scrollable = 'on';
rD = 0;
addDHeader('Mass  (steel + contents, consistent mass)');
h.dMass = addDNum('Extra mass per free joint (kg)',p0.jointMass);
addDHeader('Modal analysis');
h.dNm = addDNum('Number of modes',p0.dyn.nModes);
addDButton('Run modal analysis',@runModal,[0.1 0.5 0.2]);
h.dMode = addDDrop('Show mode shape',{'1'},'1',@drawMode);
addDHeader('Damping (Rayleigh, modes 1 and 2)');
h.dZeta = addDNum('Damping ratio zeta (%)',p0.dyn.zeta*100);
addDHeader('Dynamic load  F(t) = P0 f(t)');
h.dSrc  = addDDrop('Load source',{'Joint force x f(t)','Static load case x f(t)', ...
    'Ground acceleration X (earthquake)'},p0.dyn.source,[]);
h.dNode = addDDrop('Loaded joint',nodeNames,nodeNames{p0.dyn.node},[]);
h.dDir  = addDDrop('Direction',{'X','Y'},p0.dyn.dir,[]);
h.dP0   = addDNum('Peak force P0 (kN)',p0.dyn.P0);
h.dFun  = addDDrop('Time function f(t)',pf_time_functions(),p0.dyn.func,[]);
h.dTd   = addDNum('Pulse / ramp duration t_d (s)',p0.dyn.td);
h.dFreq = addDNum('Forcing frequency (Hz)',p0.dyn.freq);
h.dPGA  = addDNum('Peak ground accel. PGA (g)',p0.dyn.PGA);
addDHeader('Vehicle impact  (sets P0 and t_d)');
h.dVm = addDNum('Vehicle mass (kg)',p0.dyn.vehMass);
h.dVv = addDNum('Vehicle speed (km/h)',p0.dyn.vehSpeed);
h.dVk = addDNum('Vehicle crush stiffness (kN/m)',p0.dyn.vehK);
addDButton('Set pulse from vehicle impact',@setVehiclePulse,[0.15 0.35 0.7]);
addDHeader('Newmark time integration (average accel.)');
h.dT  = addDNum('Total time (s)',p0.dyn.Tend);
h.dDt = addDNum('Time step dt (s), 0 = auto',p0.dyn.dt);
h.dMonN = addDDrop('Monitor joint',nodeNames,nodeNames{3},[]);
h.dMonD = addDDrop('Monitor direction',{'X','Y'},'X',[]);
addDButton('Run time history',@runDynamic,[0.1 0.5 0.2]);
addDButton('Play deformed shape vs time',@playDynamic,[0.55 0.3 0.65]);
rD = rD + 1;
h.dTxt = uitextarea(gDi,'Editable','off','FontName','Consolas','FontSize',10);
h.dTxt.Layout.Row = [rD rD+13];  h.dTxt.Layout.Column = [1 2];
rD = rD + 13;
gDi.RowHeight = repmat({24},1,rD);
gDr = uigridlayout(gDy,[3 2]);  gDr.RowHeight = {'1x','1x',34};
axDy1 = uiaxes(gDr);  axDy1.Layout.Row = 1;  axDy1.Layout.Column = 1;
axDy2 = uiaxes(gDr);  axDy2.Layout.Row = 1;  axDy2.Layout.Column = 2;
axDy3 = uiaxes(gDr);  axDy3.Layout.Row = 2;  axDy3.Layout.Column = 1;
axDy4 = uiaxes(gDr);  axDy4.Layout.Row = 2;  axDy4.Layout.Column = 2;
gDs = uigridlayout(gDr,[1 3]);  gDs.Layout.Row = 3;  gDs.Layout.Column = [1 2];
gDs.Padding = [0 0 0 0];  gDs.ColumnWidth = {70,'1x',150};
uilabel(gDs,'Text','Time (s):');
h.dSlider = uislider(gDs,'Limits',[0 1],'Value',0,'MajorTicks',[], ...
    'ValueChangingFcn',@(~,ev)drawDynFrame(ev.Value),'ValueChangedFcn',@(s,~)drawDynFrame(s.Value));
h.dSlLbl = uilabel(gDs,'Text','t = 0.000 s','FontWeight','bold');
modal = [];  dynRes = [];

% 4c structure editor -------------------------------------------------------
tSE = uitab(tg,'Title',[char(9733) ' Structure editor']);
gSE = uigridlayout(tSE,[1 2]);  gSE.ColumnWidth = {500,'1x'};
gSEi = uigridlayout(gSE,[40 4]);  gSEi.ColumnWidth = {'1.2x','0.8x','1.2x','0.8x'};
gSEi.RowSpacing = 3;  gSEi.Scrollable = 'on';
rS = 1;
lb = uilabel(gSEi,'Text','Generate a structure, or type nodes and members in the tables (any size).', ...
    'FontWeight','bold','FontColor',[0 0.3 0.6]);
lb.Layout.Row = rS;  lb.Layout.Column = [1 4];
rS = rS + 1;
lb = uilabel(gSEi,'Text','Template');  lb.Layout.Row = rS;  lb.Layout.Column = 1;
h.seTpl = uidropdown(gSEi,'Items',{'Multi-bay pipe rack','Portal frame','Pipe bridge truss (Pratt)', ...
    'T-support (cantilever pipe support)','Copy of braced pipe frame (sketch)'});
h.seTpl.Layout.Row = rS;  h.seTpl.Layout.Column = [2 4];
rS = rS + 1;  h.seNb = addSNum('Bays / panels',3,1);  h.seNt = addSNum('Tiers',2,3);
rS = rS + 1;  h.seB  = addSNum('Bay width (m)',6,1);  h.seH  = addSNum('Tier height (m)',4,3);
rS = rS + 1;  h.seWp = addSNum('Pipe load (kN/m)',-8,1);  h.seFl = addSNum('Lateral / tier (kN)',20,3);
rS = rS + 1;
lb = uilabel(gSEi,'Text','Bracing');  lb.Layout.Row = rS;  lb.Layout.Column = 1;
h.seBr = uidropdown(gSEi,'Items',{'None','X-brace end bays','X-brace all bays','Diagonal every bay'}, ...
    'Value','X-brace end bays');
h.seBr.Layout.Row = rS;  h.seBr.Layout.Column = 2;
bt = uibutton(gSEi,'Text','Generate','ButtonPushedFcn',@(~,~)generateStructure(), ...
    'BackgroundColor',[0.15 0.35 0.7],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = rS;  bt.Layout.Column = [3 4];
[h.seN,rN]  = addSTable('Nodes',{'Name','X (m)','Y (m)','Support'}, ...
    {'char','numeric','numeric',{'Free','Fixed','Pin','Roller (v restrained)','Roller (u restrained)'}},150, ...
    @()addSRow('seN',{'N',0,0,'Free'}),@()delSRow('seN'));
[h.seM,rM]  = addSTable('Members',{'Name','Node i','Node j','Section','Connection'}, ...
    {'char','char','char',{'Main pipe','Brace pipe'},{'Rigid','Pinned'}},170, ...
    @()addSRow('seM',{'M','','','Main pipe','Rigid'}),@()delSRow('seM'));
[h.seJ,rJ]  = addSTable('Joint loads',{'Node','Fx (kN)','Fy (kN)','M (kNm)'}, ...
    {'char','numeric','numeric','numeric'},90,@()addSRow('seJ',{'',0,0,0}),@()delSRow('seJ'));
[h.seW,rW]  = addSTable('Member loads',{'Member','Direction','w (kN/m)'}, ...
    {'char',pf_load_dirs(),'numeric'},90,@()addSRow('seW',{'','Global Y',0}),@()delSRow('seW'));
rS = rS + 1;
bt = uibutton(gSEi,'Text','Analyse this structure','ButtonPushedFcn',@(~,~)useCustom(), ...
    'BackgroundColor',[0.1 0.5 0.2],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = rS;  bt.Layout.Column = [1 2];
bt = uibutton(gSEi,'Text','Save structure...','ButtonPushedFcn',@(~,~)saveStructure());
bt.Layout.Row = rS;  bt.Layout.Column = 3;
bt = uibutton(gSEi,'Text','Load structure...','ButtonPushedFcn',@(~,~)loadStructure());
bt.Layout.Row = rS;  bt.Layout.Column = 4;
rS = rS + 1;
h.seMsg = uilabel(gSEi,'Text','','WordWrap','on','FontColor',[0 0.35 0]);
h.seMsg.Layout.Row = [rS rS+1];  h.seMsg.Layout.Column = [1 4];
rS = rS + 1;
gSEi.RowHeight = repmat({24},1,rS);
gSEi.RowHeight{rN} = 150;  gSEi.RowHeight{rM} = 170;  gSEi.RowHeight{rJ} = 90;  gSEi.RowHeight{rW} = 90;
axSE = uiaxes(gSE);
writeEditor(p0.custom);

% 4d validation -------------------------------------------------------------
tV = uitab(tg,'Title',[char(9733) ' Validation']);
gV = uigridlayout(tV,[3 2]);  gV.RowHeight = {32,'1.3x','1x'};  gV.ColumnWidth = {'1x','1x'};
gVa = uigridlayout(gV,[1 4]);  gVa.Layout.Row = 1;  gVa.Layout.Column = [1 2];
gVa.Padding = [0 0 0 0];  gVa.ColumnWidth = {180,280,'1x',10};
uibutton(gVa,'Text','Run validation suite','ButtonPushedFcn',@(~,~)runValidation(), ...
    'BackgroundColor',[0.1 0.5 0.2],'FontColor',[1 1 1],'FontWeight','bold');
uibutton(gVa,'Text','Compare with OpenSees results (.csv)...','ButtonPushedFcn',@(~,~)compareOpenSees());
h.vLbl = uilabel(gVa,'Text',['Closed-form benchmarks, the hand calculation (PDF) and third-party ' ...
    'software (OpenSees) check the same matrix code.'],'WordWrap','on');
h.tblV = uitable(gV);  h.tblV.Layout.Row = 2;  h.tblV.Layout.Column = [1 2];
axV = uiaxes(gV);  axV.Layout.Row = 3;  axV.Layout.Column = 1;
h.vTxt = uitextarea(gV,'Editable','off','FontName','Consolas','FontSize',10);
h.vTxt.Layout.Row = 3;  h.vTxt.Layout.Column = 2;

% 4e OpenSees ---------------------------------------------------------------
tOS = uitab(tg,'Title',[char(9733) ' OpenSees']);
gOS = uigridlayout(tOS,[1 2]);  gOS.ColumnWidth = {340,'1x'};
gOi = uigridlayout(gOS,[60 2]);  gOi.ColumnWidth = {'1.25x','1x'};
gOi.RowSpacing = 3;  gOi.Scrollable = 'on';
osCfg0 = pf_opensees_defaults();
rO = 0;
addOHeader('1. Python and OpenSeesPy');
rO = rO + 1;
h.osPy = uieditfield(gOi,'text','Value',pf_find_python());
h.osPy.Layout.Row = rO;  h.osPy.Layout.Column = [1 2];
h.osPy.Tooltip = 'Python executable used to run OpenSeesPy';
rO = rO + 1;
bt = uibutton(gOi,'Text','Find Python','ButtonPushedFcn',@(~,~)osDetect());
bt.Layout.Row = rO;  bt.Layout.Column = 1;
bt = uibutton(gOi,'Text','Check OpenSeesPy','ButtonPushedFcn',@(~,~)osCheck());
bt.Layout.Row = rO;  bt.Layout.Column = 2;
rO = rO + 1;
bt = uibutton(gOi,'Text','Install OpenSeesPy (pip install openseespy)','ButtonPushedFcn',@(~,~)osInstall());
bt.Layout.Row = rO;  bt.Layout.Column = [1 2];
addOHeader('2. Files');
rO = rO + 1;
h.osDir = uieditfield(gOi,'text','Value',fullfile(fileparts(mfilename('fullpath')),'opensees_runs'));
h.osDir.Layout.Row = rO;  h.osDir.Layout.Column = [1 2];
rO = rO + 1;
bt = uibutton(gOi,'Text','Browse folder...','ButtonPushedFcn',@(~,~)osBrowse());
bt.Layout.Row = rO;  bt.Layout.Column = 1;
bt = uibutton(gOi,'Text','Open folder','ButtonPushedFcn',@(~,~)osOpenFolder());
bt.Layout.Row = rO;  bt.Layout.Column = 2;
h.osBase = addOText('File name (base)',osCfg0.base);
addOHeader('3. Analyses to run in OpenSees');
h.osStat = addOCheck('Static (displacements, reactions, forces)',osCfg0.doStatic);
h.osModal = addOCheck('Modal (natural frequencies)',osCfg0.doModal);
h.osHist = addOCheck('Time history (settings of Dynamic tab)',osCfg0.doHist);
h.osNm = addONum('Number of modes',6);
addOHeader('4. OpenSees model settings');
h.osTransf = addODrop('Geometric transformation',{'Linear','PDelta','Corotational'},osCfg0.transf);
h.osMass = addODrop('Element mass',{'Consistent (-cMass)','Lumped'},osCfg0.mass);
h.osRay = addOCheck('Rayleigh damping in trusses + springs (-doRayleigh)',logical(osCfg0.doRayleigh));
h.osSys = addODrop('Equation solver (system)',{'FullGeneral','BandGeneral','UmfPack'},osCfg0.system);
h.osNum = addODrop('DOF numberer',{'Plain','RCM'},osCfg0.numberer);
h.osEig = addODrop('Eigen solver',{'-fullGenLapack','-genBandArpack'},osCfg0.eigen);
h.osGam = addONum('Newmark gamma',osCfg0.gamma);
h.osBet = addONum('Newmark beta',osCfg0.beta);
h.osTol = addONum('Pass tolerance (%)',osCfg0.tol);
rO = rO + 1;
bt = uibutton(gOi,'Text','Reset to settings that match the app','ButtonPushedFcn',@(~,~)osReset());
bt.Layout.Row = rO;  bt.Layout.Column = [1 2];
addOHeader('5. Run');
rO = rO + 1;
bt = uibutton(gOi,'Text','Run OpenSees and compare','ButtonPushedFcn',@(~,~)osRun(), ...
    'BackgroundColor',[0.1 0.5 0.2],'FontColor',[1 1 1],'FontWeight','bold');
bt.Layout.Row = rO;  bt.Layout.Column = [1 2];
rO = rO + 1;
bt = uibutton(gOi,'Text','Only write script','ButtonPushedFcn',@(~,~)osWrite());
bt.Layout.Row = rO;  bt.Layout.Column = 1;
bt = uibutton(gOi,'Text','Show script','ButtonPushedFcn',@(~,~)osShowScript());
bt.Layout.Row = rO;  bt.Layout.Column = 2;
rO = rO + 1;
h.osInfo = uitextarea(gOi,'Editable','off','FontName','Consolas','FontSize',10);
h.osInfo.Layout.Row = [rO rO+9];  h.osInfo.Layout.Column = [1 2];
rO = rO + 9;
gOi.RowHeight = repmat({24},1,rO);
gOr = uigridlayout(gOS,[3 2]);  gOr.RowHeight = {'1x','1x',150};
axOs1 = uiaxes(gOr);  axOs1.Layout.Row = 1;  axOs1.Layout.Column = 1;
axOs2 = uiaxes(gOr);  axOs2.Layout.Row = 1;  axOs2.Layout.Column = 2;
h.osTbl = uitable(gOr);  h.osTbl.Layout.Row = 2;  h.osTbl.Layout.Column = [1 2];
h.osLog = uitextarea(gOr,'Editable','off','FontName','Consolas','FontSize',10);
h.osLog.Layout.Row = 3;  h.osLog.Layout.Column = [1 2];
h.osLog.Value = {'OpenSees log: click "Run OpenSees and compare".'};

% 4f Spring supports: how a spring support works (on its own, not on the frame)
tSP = uitab(tg,'Title',[char(9733) ' Spring supports']);
gSP = uigridlayout(tSP,[3 2]);  gSP.RowHeight = {30,'1x',175};  gSP.ColumnWidth = {'1.4x','1x'};
h.spMsg = uilabel(gSP,'Text','','FontWeight','bold','FontSize',13);
h.spMsg.Layout.Row = 1;  h.spMsg.Layout.Column = 1;
h.spBtn = uibutton(gSP,'Text','Use spring supports','ButtonPushedFcn',@(~,~)useSprings(), ...
    'BackgroundColor',[0.5 0 0.55],'FontColor',[1 1 1],'FontWeight','bold');
h.spBtn.Layout.Row = 1;  h.spBtn.Layout.Column = 2;
axSP = uiaxes(gSP);  axSP.Layout.Row = 2;  axSP.Layout.Column = 1;
h.spTxt = uitextarea(gSP,'Editable','off','FontSize',13);
h.spTxt.Layout.Row = 2;  h.spTxt.Layout.Column = 2;
h.spTbl = uitable(gSP,'ColumnName',{'Support','u (mm)','v (mm)','theta (rad)', ...
    'Rx = -kx u (kN)','Ry = -ky v (kN)','M = -kth theta (kNm)'},'RowName',{});
h.spTbl.Layout.Row = 3;  h.spTbl.Layout.Column = [1 2];

% 2 inputs & assumptions
t0 = uitab(tg,'Title','Inputs & assumptions');
g0 = uigridlayout(t0,[2 1]);  g0.RowHeight = {44,'1x'};
uilabel(g0,'WordWrap','on','Text',['Every value below is used in the analysis and can be changed in the left panel. ' ...
    '"Default" is the starting value; "Basis" says where it came from. Changed values are marked with *.']);
h.tblA = uitable(g0);

% 3 stiffness matrix
t2 = uitab(tg,'Title','Stiffness matrix');
g2 = uigridlayout(t2,[2 2]);  g2.RowHeight = {28,'1x'};  g2.ColumnWidth = {'1.5x','1x'};
g2a = uigridlayout(g2,[1 4]);  g2a.Layout.Row = 1;  g2a.Layout.Column = [1 2];
g2a.Padding = [0 0 0 0];  g2a.ColumnWidth = {55,260,65,110};
uilabel(g2a,'Text','Matrix:');
h.matSel = uidropdown(g2a,'Items',{'Global K (all DOFs)','Reduced K_ff (free DOFs)', ...
    'Element k'' (local)','Element k = T''k''T (global)','Element transformation T'}, ...
    'ValueChangedFcn',@(~,~)showMatrix());
uilabel(g2a,'Text','Element:');
h.elSel = uidropdown(g2a,'Items',{'-'},'ValueChangedFcn',@(~,~)showMatrix());
h.tblK = uitable(g2);  h.tblK.Layout.Row = 2;  h.tblK.Layout.Column = 1;
ax2 = uiaxes(g2);      ax2.Layout.Row = 2;     ax2.Layout.Column = 2;

% 4 displacements
t3 = uitab(tg,'Title','Displacements & slopes');
g3 = uigridlayout(t3,[4 1]);  g3.RowHeight = {22,'1x',22,'1x'};
uilabel(g3,'Text','Joint translations and slopes (rotations)','FontWeight','bold');
h.tblU = uitable(g3);
uilabel(g3,'Text','Support reactions  R = K*D - F','FontWeight','bold');
h.tblR = uitable(g3);

% 5 member forces
t4 = uitab(tg,'Title','Member forces & checks');
g4 = uigridlayout(t4,[2 1]);  g4.RowHeight = {22,'1x'};
uilabel(g4,'Text','Member end forces (local axes, N tension +), combined stress and Euler buckling check', ...
    'FontWeight','bold');
h.tblF = uitable(g4);

% 6 comparison
t5 = uitab(tg,'Title','Configuration comparison');
g5 = uigridlayout(t5,[2 3]);  g5.RowHeight = {'1x',180};
ax5a = uiaxes(g5);  ax5b = uiaxes(g5);  ax5c = uiaxes(g5);
h.tblC = uitable(g5);  h.tblC.Layout.Row = 2;  h.tblC.Layout.Column = [1 3];

% 7 parametric study
t6 = uitab(tg,'Title','Parametric study');
g6 = uigridlayout(t6,[3 2]);  g6.RowHeight = {30,'1x',60};
g6a = uigridlayout(g6,[1 3]);  g6a.Layout.Row = 1;  g6a.Layout.Column = [1 2];
g6a.Padding = [0 0 0 0];  g6a.ColumnWidth = {75,300,130};
uilabel(g6a,'Text','Parameter:');
h.swSel = uidropdown(g6a,'Items',{'Main pipe wall thickness','Main pipe outer diameter', ...
    'Brace outer diameter','Support spring stiffness','Elastic modulus E','Load factor'});
uibutton(g6a,'Text','Run sweep','ButtonPushedFcn',@(~,~)runSweep());
ax6a = uiaxes(g6);  ax6a.Layout.Row = 2;  ax6a.Layout.Column = 1;
ax6b = uiaxes(g6);  ax6b.Layout.Row = 2;  ax6b.Layout.Column = 2;
h.swTxt = uitextarea(g6,'Editable','off','FontName','Consolas');
h.swTxt.Layout.Row = 3;  h.swTxt.Layout.Column = [1 2];

% 8 calculations
t7 = uitab(tg,'Title','Step-by-step calculations');
g7 = uigridlayout(t7,[1 1]);
h.calc = uitextarea(g7,'Editable','off','FontName','Consolas','FontSize',11);

runAnalysis();
tg.SelectionChangedFcn = @(~,~)autoFill();

%% callbacks
    function runAnalysis()
        try
            p = readParams();
            model = pf_build_model(p);
            res   = pf_solve(model);
        catch err
            h.status.Text = ['Error: ' err.message];
            h.status.FontColor = [0.8 0 0];
            if ~h.auto.Value, uialert(fig,err.message,'Analysis error'); end
            return
        end
        h.status.FontColor = [0 0.35 0];
        pf_plot_frame(ax1,model,[],1);
        title(ax1,'Frame, supports and applied joint loads');
        drawDiagram();
        h.smMem.Items = model.enames;
        drawSM();
        drawLoadStep(h.lfSlider.Value);
        updateNodeLists();
        modal = [];  dynRes = [];
        run3D();
        updateSummary();
        updateTables();
        updateAssumptions(p);
        h.elSel.Items = model.enames;
        if tg.SelectedTab == tSP, updateSprings(); end
        showMatrix();
        h.calc.Value = splitlines(pf_report(model,res));
        h.status.Text = sprintf('Analysis done: u_C = %.3f mm, K_lat = %.2f kN/mm, max util = %.2f', ...
            res.uTop*1e3,res.Klat/1e3,res.maxUtil);
    end

    function onChange()
        if h.auto.Value, runAnalysis(); end
    end

    function on3DChange()
        if h.auto.Value, run3D(); end
    end

%% loads
    function addLoadRow()
        D = h.loadTbl.Data;
        h.loadTbl.Data = [D; {'D',0,0,0}];
        onChange();
    end

    function removeLoadRow()
        D = h.loadTbl.Data;
        if size(D,1) > 1
            h.loadTbl.Data = D(1:end-1,:);
            onChange();
        else
            h.status.Text = 'At least one load row is kept (set it to zero instead).';
        end
    end

    function tbl = readLoads()
        D = h.loadTbl.Data;
        tbl = zeros(size(D,1),4);
        for k = 1:size(D,1)
            n = find(strcmp(nodeNames,D{k,1}),1);
            if isempty(n), error('Load row %d: unknown joint.',k); end
            v = [D{k,2:4}];
            if numel(v) ~= 3 || any(~isfinite(v)), error('Load row %d: enter numbers for Fx, Fy and M.',k); end
            tbl(k,:) = [n v];
        end
    end

%% deformed shape and force diagrams
    function drawDiagram()
        if isempty(res), return; end
        sel = h.diagSel.Value;
        if strcmp(sel,'Deformed shape')
            sc = h.dScale.Value;
            if sc <= 0, sc = h.scale.Value; end
            if sc <= 0, sc = autoScale(); end
            pf_plot_frame(axD,model,res,sc);
            hold(axD,'on');
            for n = 1:size(model.nodes,1)
                if any(model.support(n,:)), continue; end
                u = res.U(3*n-2:3*n);
                xn = model.nodes(n,1) + sc*u(1);  yn = model.nodes(n,2) + sc*u(2);
                plot(axD,xn,yn,'o','MarkerSize',7,'MarkerFaceColor',[1 0.8 0],'MarkerEdgeColor','k','HandleVisibility','off');
                text(axD,xn,yn-0.45,sprintf('u=%.3f mm\nv=%.3f mm\n%s=%.2e rad',u(1)*1e3,u(2)*1e3,char(952),u(3)), ...
                    'FontSize',8,'BackgroundColor',[1 1 1 0.7],'HorizontalAlignment','center','VerticalAlignment','top');
            end
            hold(axD,'off');
            h.dInfo.Text = sprintf('Scale x%.0f.  Yellow markers: free joints with displacement and slope values.',sc);
        else
            pf_plot_diagram(axD,model,res,sel,h.dScale.Value);
            h.dInfo.Text = 'Blue = tension / positive, red = compression / negative.  Values at member ends.';
        end
    end

%%  shear force and bending moment diagrams
    function drawSM()
        if isempty(res), return; end
        pf_plot_diagram(axSFD,model,res,'Shear force V',0);
        pf_plot_diagram(axBMD,model,res,'Bending moment M',0);
        e = find(strcmp(model.enames,h.smMem.Value),1);
        if isempty(e), e = 1; end
        q  = res.q(e,:);  Le = res.el(e).L;
        x  = linspace(0,Le,60);
        [~,Vx,Mx] = pf_internal(model,res,e,x);   % V linear, M parabolic under w
        plotMember(axMV,x,Vx,'V (kN)',sprintf('Shear force V(x) in %s',model.enames{e}));
        plotMember(axMM,x,Mx,'M (kN m)',sprintf('Bending moment M(x) in %s',model.enames{e}));
        wtxt = '';
        if any(model.wloc(e,:))
            [mm,km] = max(abs(Mx));
            wtxt = sprintf(',  w'' = (%.2f, %.2f) kN/m, |M|max = %.3f kNm at x = %.2f m', ...
                model.wloc(e,1),model.wloc(e,2),mm,x(km));
        end
        if model.truss(e) && ~any(model.wloc(e,:))
            h.smInfo.Text = sprintf('%s is a hinged brace (type 3): V = M = 0, axial force N = %.2f kN', ...
                model.enames{e},res.N(e));
        else
            h.smInfo.Text = sprintf('%s:  N = %.2f kN,  V_i = %.3f kN,  M_i = %.3f kNm,  M_j = %.3f kNm%s', ...
                model.enames{e},res.N(e),q(2),-q(3),q(6),wtxt);
        end
    end

    function plotMember(ax,x,y,yl,ttl)
        cla(ax);  hold(ax,'on');
        col = [0 0.45 0.74];
        fill(ax,[x fliplr(x)],[y zeros(size(y))],col,'FaceAlpha',0.25,'EdgeColor',col,'LineWidth',1.5);
        plot(ax,x([1 end]),[0 0],'k-','LineWidth',1);
        text(ax,x(1),y(1),sprintf(' %.3f',y(1)),'VerticalAlignment','bottom','FontWeight','bold');
        text(ax,x(end),y(end),sprintf('%.3f ',y(end)),'HorizontalAlignment','right', ...
            'VerticalAlignment','bottom','FontWeight','bold');
        hold(ax,'off');  grid(ax,'on');
        xlabel(ax,'x from end i (m)');  ylabel(ax,yl);  title(ax,ttl);
        yr = max(abs(y));  if yr < 1e-9, yr = 1; end
        xlim(ax,[x(1) x(end)]);  ylim(ax,[-1.3 1.3]*yr);
    end

%% load application animation
    function setLoadMax()
        h.lfSlider.Limits = [0 h.lfMax.Value];
        h.lfSlider.Value  = min(h.lfSlider.Value,h.lfMax.Value);
        drawLoadStep(h.lfSlider.Value);
    end

    function drawLoadStep(lf)
        if isempty(res), return; end
        h.lfLbl.Text = sprintf('= %.2f',lf);
        sc = h.scale.Value;
        if sc <= 0, sc = autoScale(); end
        pf_plot_frame(axL,model,res,sc,lf);
        title(axL,sprintf('Load factor %.2f  ->  u_C = %.3f mm',lf,lf*res.uTop*1e3));

        Fxt  = sum(res.F(1:3:end));
        uRef = res.uTop;  xl = sprintf('Drift at %s, u (mm)',model.names{model.topNode});
        yl = 'Total horizontal load (kN)';
        if abs(Fxt) < 1e-9                       % gravity-type loading: use the largest deflection
            Fxt = abs(sum(res.F(2:3:end)));
            [~,kv] = max(abs(res.U(2:3:end)));  uRef = res.U(3*kv-1);
            xl = sprintf('Vertical deflection at %s, v (mm)',model.names{kv});
            yl = 'Total vertical load (kN)';
        end
        lmax = h.lfSlider.Limits(2);
        lam  = linspace(0,lmax,50);
        cla(axP);  hold(axP,'on');
        plot(axP,lam*uRef*1e3,lam*Fxt,'-','LineWidth',2,'Color',[0 0.45 0.74]);
        plot(axP,lf*uRef*1e3,lf*Fxt,'o','MarkerSize',10,'MarkerFaceColor',[0.85 0.33 0.1],'MarkerEdgeColor','k');
        xline(axP,sign(uRef+eps)*res.driftAllow*1e3,'r--',sprintf('H/%g',model.driftLimit));
        lamY = 1/max(res.maxUtil,eps);
        if lamY <= lmax
            yline(axP,lamY*Fxt,'m--','first yield');
        end
        hold(axP,'off');  grid(axP,'on');
        xlabel(axP,xl);  ylabel(axP,yl);
        title(axP,'Load - displacement (linear elastic)');

        lamD = res.driftAllow/max(abs(res.uTop),eps);
        lamB = 1/max(res.maxBuck,eps);
        h.lInfo.Value = {
            sprintf('Load factor %.2f : loads = %.2f x load table,  u_C = %.4f mm,  max utilisation = %.3f,  max N/Pcr = %.3f', ...
                lf,lf,lf*res.uTop*1e3,lf*res.maxUtil,lf*res.maxBuck)
            sprintf('Load factor that reaches: drift limit = %.2f   first yield (%s) = %.2f   brace buckling (%s) = %.2f', ...
                lamD,res.maxUtilMember,lamY,res.maxBuckMember,lamB)
            'Linear elastic analysis: every response scales with the load factor until the first limit is reached.'};
    end

    function playLoad()
        if isempty(res), return; end
        switch h.speed.Value
            case 'Slow',  nStep = 60;  dt = 0.05;
            case 'Fast',  nStep = 20;  dt = 0.01;
            otherwise,    nStep = 35;  dt = 0.03;
        end
        tg.SelectedTab = tL;
        lmax = h.lfSlider.Limits(2);
        for lf = linspace(0,lmax,nStep)
            if ~isvalid(fig), return; end
            h.lfSlider.Value = lf;
            drawLoadStep(lf);
            drawnow;  pause(dt);
        end
    end

%% 3-D analysis
    function run3D()
        try
            p = readParams();
            if strncmp(p.structure,'Custom',6)
                h.txt3.Value = {'The 3-D model is built from the braced pipe frame (sketch).', ...
                    'Switch "Structure to analyse" back to the sketch frame to use this tab.'};
                cla(ax3);  res3 = [];  return
            end
            m3   = pf3_build(p);
            res3 = pf3_solve(m3);
        catch err
            h.txt3.Value = {'3-D analysis error:',err.message};
            return
        end
        draw3D(h.lf3.Value);
    end

    function draw3D(lf)
        if isempty(res3), return; end
        sc = h.sc3.Value;
        if sc <= 0
            ut = res3.U;  ut(repmat([false false false true true true],1,numel(ut)/6)) = 0;
            span = max(m3.nodes(:,1)) - min(m3.nodes(:,1));
            sc = 0.12*span/max(max(abs(ut)),eps);
            sc = 10^floor(log10(sc)) * round(sc/10^floor(log10(sc)));
        end
        pf3_plot(ax3,m3,res3,sc,lf);
        r = res3;  nC = 3;  nD = 4;  nCb = m3.nBase + 3;  nDb = m3.nBase + 4;
        uC  = r.U(6*nC-5:6*nC-3)*1e3;   uCb = r.U(6*nCb-5:6*nCb-3)*1e3;
        uD  = r.U(6*nD-5:6*nD-3)*1e3;   uDb = r.U(6*nDb-5:6*nDb-3)*1e3;
        h.txt3.Value = {
            sprintf('Scale x%.0f, load factor %.2f',sc,lf)
            sprintf('Joint C  : ux=%.3f uy=%.3f uz=%.3f mm',lf*uC)
            sprintf('Joint D  : ux=%.3f uy=%.3f uz=%.3f mm',lf*uD)
            sprintf('Joint C'' : ux=%.3f uy=%.3f uz=%.3f mm',lf*uCb)
            sprintf('Joint D'' : ux=%.3f uy=%.3f uz=%.3f mm',lf*uDb)
            sprintf('Max |displacement| = %.3f mm at %s',lf*r.maxDisp*1e3,r.maxDispNode)
            sprintf('Out-of-plane stiffness Fz/uz(C) = %s',stiffStr(m3.Fz,r.U(6*m3.FzNode-3)))
            sprintf('Max utilisation = %.3f (%s)',lf*r.maxUtil,r.maxUtilMember)
            sprintf('Max N/Pcr = %.3f (%s)',lf*r.maxBuck,r.maxBuckMember)
            sprintf('Steel mass = %.0f kg',r.totalMass)
            sprintf('Equilibrium: %.1e %.1e %.1e kN',r.eq)
            'Drag in the plot to rotate the 3-D view.'};
    end

    function animate3D()
        if isempty(res3), run3D(); end
        if isempty(res3), return; end
        tg.SelectedTab = t3d;
        for lf = linspace(0,max(h.lf3.Value,0.01),30)
            if ~isvalid(fig), return; end
            draw3D(lf);  drawnow;  pause(0.03);
        end
    end

    function fieldEdited(key)
        h.(key).Value = 'Custom';       % a typed value overrides the preset
        onChange();
    end

    function pipePreset(which)
        k = find(strcmp(pipes(:,1),h.([which 'Pipe']).Value));
        if ~isempty(k)
            h.([which 'Do']).Value = pipes{k,2};
            h.([which 'T']).Value  = pipes{k,3};
        end
        onChange();
    end

    function materialPreset()
        k = find(strcmp(mats(:,1),h.mat.Value));
        if ~isempty(k)
            h.E.Value = mats{k,2};  h.fy.Value = mats{k,3};  h.rho.Value = mats{k,4};
        end
        onChange();
    end

    function resetDefaults()
        setControls(p0);
        runAnalysis();
        h.status.Text = 'All inputs reset to default values.';
    end

    function saveInputs()
        [f,pth] = uiputfile('*.mat','Save inputs','PipeFrame_inputs.mat');
        figure(fig);
        if isequal(f,0), return; end
        p = readParams(); 
        save(fullfile(pth,f),'p');
        h.status.Text = ['Inputs saved: ' fullfile(pth,f)];
    end

    function loadInputs()
        [f,pth] = uigetfile('*.mat','Load inputs');
        figure(fig);
        if isequal(f,0), return; end
        S = load(fullfile(pth,f));
        if ~isfield(S,'p')
            uialert(fig,'File does not contain an input struct "p".','Load inputs');  return
        end
        q = p0;
        fn = fieldnames(S.p);
        for k = 1:numel(fn), q.(fn{k}) = S.p.(fn{k}); end
        if ~isfield(S.p,'loadTable') && isfield(S.p,'Fx')      % older input files
            q.loadTable = [S.p.loadNode S.p.Fx S.p.Fy 0];
        end
        setControls(q);
        runAnalysis();
    end

    function runComparison()
        try
            p = readParams();
            if strncmp(p.structure,'Custom',6), error('The bracing comparison is for the braced pipe frame (sketch).'); end
            C = pf_compare(p);
        catch err
            uialert(fig,err.message,'Comparison error');  return
        end
        n = numel(C.name);
        cla(ax5a);  bar(ax5a,C.uTop*1e3,'FaceColor',[0.85 0.33 0.1]);
        yline(ax5a,C.driftAllow*1e3,'r--',sprintf('H/%g',p.driftLimit),'LineWidth',1.5);
        title(ax5a,'Lateral drift at C');  ylabel(ax5a,'u_C (mm)');
        cla(ax5b);  bar(ax5b,C.Klat/1e3,'FaceColor',[0 0.45 0.74]);
        title(ax5b,'Lateral stiffness');   ylabel(ax5b,'K = P/u_C (kN/mm)');
        cla(ax5c);  bar(ax5c,C.eff,'FaceColor',[0.47 0.67 0.19]);
        title(ax5c,'Stiffness gain per kg of brace');  ylabel(ax5c,'(kN/m) / kg');
        for a = [ax5a ax5b ax5c]
            a.XTick = 1:n;  a.XTickLabel = C.name;  a.XTickLabelRotation = 30;  grid(a,'on');
        end
        D = cell(n,8);
        for k = 1:n
            D(k,:) = {C.name{k},sprintf('%.3f',C.uTop(k)*1e3),sprintf('%.2f',C.Klat(k)/1e3), ...
                sprintf('%.1f',C.gain(k)),sprintf('%.1f',C.braceMass(k)), ...
                sprintf('%.1f',C.eff(k)),sprintf('%.3f',C.maxUtil(k)),yesNo(C.driftOK(k))};
        end
        h.tblC.Data = D;
        h.tblC.ColumnName = {'Configuration','Drift u_C (mm)','K (kN/mm)','K / K_bare', ...
            'Added steel (kg)','dK per kg','Max util','Drift OK'};
        tg.SelectedTab = t5;
        [~,ib] = max(C.eff);
        h.status.Text = sprintf('Comparison done. Most mass-efficient bracing: %s', C.name{ib});
    end

    function runSweep()
        % works for the sketch frame and for any structure from the Structure editor
        try
            p = readParams();
            h.status.Text = 'Running the parametric sweep...';  drawnow;
            S = pf_sweep(p,h.swSel.Value);
        catch err
            uialert(fig,err.message,'Sweep error');  return
        end
        cla(ax6a);  hold(ax6a,'on');
        plot(ax6a,S.x,S.uMax*1e3,'-o','LineWidth',2,'Color',[0 0.45 0.74]);
        lg = {'Largest displacement (any joint)'};
        if ~S.isCustom
            plot(ax6a,S.x,abs(S.uBr)*1e3,'-^','LineWidth',1.5,'Color',[0.47 0.67 0.19]);
            plot(ax6a,S.x,abs(S.uBare)*1e3,'--s','LineWidth',1.5,'Color',[0.6 0.6 0.6]);
            yline(ax6a,p.H/p.driftLimit*1e3,'r--',sprintf('H/%g',p.driftLimit));
            lg = [lg {'Drift u_C (braced)','Drift u_C (bare frame)','Drift limit'}];
        end
        hold(ax6a,'off');
        cla(ax6b);  hold(ax6b,'on');
        plot(ax6b,S.x,S.util,'-o','LineWidth',2,'Color',[0.85 0.33 0.1]);
        plot(ax6b,S.x,S.buck,'-s','LineWidth',1.5,'Color',[0.49 0.18 0.56]);
        yline(ax6b,1,'r--','limit = 1');
        hold(ax6b,'off');
        if S.logx, sc = 'log'; else, sc = 'linear'; end
        ax6a.XScale = sc;  ax6b.XScale = sc;
        if all(S.uMax > 0), ax6a.YScale = 'log'; else, ax6a.YScale = 'linear'; end
        xlabel(ax6a,S.xlabel);  ylabel(ax6a,'Displacement (mm)');  grid(ax6a,'on');
        xlabel(ax6b,S.xlabel);  ylabel(ax6b,'Ratio');  grid(ax6b,'on');
        legend(ax6a,lg,'Location','best');
        legend(ax6b,{'Max stress utilisation \sigma/f_y','Max buckling ratio N/P_{cr}'},'Location','best');
        title(ax6a,['Displacement vs ' lower(S.name)]);
        title(ax6b,['Member checks vs ' lower(S.name)]);
        txt = {sprintf('%s   (%s)',S.structName,S.name), ...
            sprintf('%-12s %14s %14s %12s %10s %10s %10s','x','u_max (mm)','u_top (mm)','K (kN/mm)','util','N/Pcr','f1 (Hz)')};
        for i = 1:numel(S.x)
            txt{end+1} = sprintf('%-12.4g %14.4f %14.4f %12.3f %10.3f %10.3f %10.2f', ...
                S.x(i),S.uMax(i)*1e3,S.uBr(i)*1e3,S.KBr(i)/1e3,S.util(i),S.buck(i),S.f1(i)); %#ok<AGROW>
        end
        if ~isempty(S.note), txt{end+1} = S.note; end
        h.swTxt.Value = txt;
        tg.SelectedTab = t6;
        h.status.Text = sprintf('Sweep done for %s: %d values of %s.',S.structName,numel(S.x),lower(S.name));
    end

    function exportReport()
        if isempty(res), runAnalysis(); end
        if isempty(res), return; end
        folder = fileparts(mfilename('fullpath'));
        stamp  = char(datetime('now','Format','yyyyMMdd_HHmmss'));
        fn = fullfile(folder,['PipeFrame_Report_' stamp '.txt']);
        fid = fopen(fn,'w','n','UTF-8');
        fprintf(fid,'%s',pf_report(model,res));
        fclose(fid);
        try
            exportgraphics(ax1,fullfile(folder,['PipeFrame_Loads_' stamp '.png']),'Resolution',200);
            exportgraphics(axD,fullfile(folder,['PipeFrame_Deformed_' stamp '.png']),'Resolution',200);
            exportgraphics(ax3,fullfile(folder,['PipeFrame_3D_' stamp '.png']),'Resolution',200);
            exportgraphics(axSFD,fullfile(folder,['PipeFrame_SFD_' stamp '.png']),'Resolution',200);
            exportgraphics(axBMD,fullfile(folder,['PipeFrame_BMD_' stamp '.png']),'Resolution',200);
        catch
        end
        h.status.Text = ['Saved: ' fn];
    end

%%  helpers
    function p = readParams()
        p = p0;
        p.H = h.H.Value;  p.a = h.a.Value;  p.b = h.b.Value;  p.c = h.c.Value;
        p.material = h.mat.Value;
        p.E   = h.E.Value*1e6;     p.fy = h.fy.Value*1e3;   p.rho = h.rho.Value;
        p.mainPipe  = h.mPipe.Value;
        p.mainDo    = h.mDo.Value/1e3;  p.mainT  = h.mT.Value/1e3;
        p.bracePipe = h.bPipe.Value;
        p.braceDo   = h.bDo.Value/1e3;  p.braceT = h.bT.Value/1e3;
        p.Kbuck     = h.Kb.Value;
        p.braces  = [h.cbAC.Value h.cbBD.Value h.cbCE.Value h.cbDF.Value];
        p.braceType   = h.bType.Value;
        p.braceAlpha  = 1;   % brace BD always lands at joint D
        p.endDiagFrame = h.endFrame.Value;
        p.memberBE = h.memBE.Value;
        p.supTypes    = arrayfun(@(d) d.Value,h.sup,'UniformOutput',false);
        p.supportMode = h.supMode.Value;
        p.ks  = h.ks.Value;  p.kth = h.kth.Value;
        p.loadTable = readLoads();
        p.W3 = h.W3.Value;  p.Fz3 = h.Fz3.Value;  p.nu = h.nu.Value;
        p.FzNode3 = find(strcmp(nodeNames,h.FzN3.Value));
        p.ties3 = h.ties3.Value;  p.planBrace3 = h.plan3.Value;
        p.sideBrace3 = h.side3.Value;  p.loadBoth3 = h.both3.Value;
        p.driftLimit = h.dLim.Value;
        p.structure    = h.struct.Value;
        p.memLoadTable = h.mloadTbl.Data;
        p.selfWeight   = h.selfW.Value;
        p.content      = h.content.Value;
        p.jointMass    = h.dMass.Value;
        p.custom       = readEditor();
        p.dyn = struct('nModes',h.dNm.Value,'zeta',h.dZeta.Value/100,'source',h.dSrc.Value, ...
            'node',max(1,find(strcmp(h.dNode.Items,h.dNode.Value),1)),'dir',h.dDir.Value, ...
            'P0',h.dP0.Value,'func',h.dFun.Value,'td',h.dTd.Value,'freq',h.dFreq.Value,'PGA',h.dPGA.Value, ...
            'vehMass',h.dVm.Value,'vehSpeed',h.dVv.Value,'vehK',h.dVk.Value,'Tend',h.dT.Value,'dt',h.dDt.Value);
        if p.jointMass < 0, error('Lumped joint mass must be >= 0.'); end
        if p.W3 <= 0 || p.nu <= -1 || p.nu >= 0.5
            error('3-D inputs: W must be positive and -1 < nu < 0.5.');
        end
        if any([p.H p.a p.b p.c p.E p.fy p.rho p.Kbuck p.driftLimit] <= 0)
            error('Geometry, material, K factor and drift limit must be positive.');
        end
        if ~strcmp(p.supportMode,'Rigid') && (p.ks <= 0 || p.kth <= 0)
            error('Spring stiffnesses must be positive.');
        end
    end

    function setControls(p)
        h.H.Value = p.H;  h.a.Value = p.a;  h.b.Value = p.b;  h.c.Value = p.c;
        h.E.Value = p.E/1e6;  h.fy.Value = p.fy/1e3;  h.rho.Value = p.rho;
        h.mat.Value   = pickItem(h.mat,p.material);
        h.mDo.Value = p.mainDo*1e3;   h.mT.Value = p.mainT*1e3;
        h.bDo.Value = p.braceDo*1e3;  h.bT.Value = p.braceT*1e3;
        h.mPipe.Value = pickItem(h.mPipe,p.mainPipe);
        h.bPipe.Value = pickItem(h.bPipe,p.bracePipe);
        h.Kb.Value = p.Kbuck;
        h.cbAC.Value = p.braces(1);  h.cbBD.Value = p.braces(2);
        h.cbCE.Value = p.braces(3);  h.cbDF.Value = p.braces(4);
        h.bType.Value = p.braceType;
        h.endFrame.Value = p.endDiagFrame;
        h.memBE.Value = p.memberBE;
        for k = 1:6
            if strcmp(p.supTypes{k},'Free'), h.sup(k).Value = 'Free'; else, h.sup(k).Value = 'Fixed'; end
        end
        h.supMode.Value = p.supportMode;  h.ks.Value = p.ks;  h.kth.Value = p.kth;
        h.loadTbl.Data = loadCell(p.loadTable,nodeNames);
        h.W3.Value = p.W3;  h.Fz3.Value = p.Fz3;  h.nu.Value = p.nu;
        h.FzN3.Value = nodeNames{p.FzNode3};
        h.ties3.Value = p.ties3;  h.plan3.Value = p.planBrace3;
        h.side3.Value = p.sideBrace3;  h.both3.Value = p.loadBoth3;
        h.dLim.Value = p.driftLimit;  h.scale.Value = 0;
        h.struct.Value = p.structure;
        h.mloadTbl.Data = p.memLoadTable;
        h.selfW.Value = p.selfWeight;
        h.content.Value = p.content;
        h.dMass.Value = p.jointMass;
        writeEditor(p.custom);
        d = p.dyn;
        h.dNm.Value = d.nModes;  h.dZeta.Value = d.zeta*100;  h.dSrc.Value = d.source;
        h.dDir.Value = d.dir;  h.dP0.Value = d.P0;  h.dFun.Value = d.func;  h.dTd.Value = d.td;
        h.dFreq.Value = d.freq;  h.dPGA.Value = d.PGA;  h.dVm.Value = d.vehMass;  h.dVv.Value = d.vehSpeed;  h.dVk.Value = d.vehK;
        h.dT.Value = d.Tend;  h.dDt.Value = d.dt;
    end

    function updateAssumptions(p)
        sup = @(q) strjoin(cellfun(@(n,s) [n ':' s],nodeNames,q.supTypes,'UniformOutput',false),', ');
        brc = @(q) strjoin(cellfun(@(n,b) [n '=' onOff(b)],{'AC','BD','CE','DF'},num2cell(q.braces),'UniformOutput',false),', ');
        R = {
          'Joint loads (Fx, Fy, M)',  loadStr(p.loadTable,nodeNames), loadStr(p0.loadTable,nodeNames), 'kN, kNm', 'From your sketch (P = 100 kN at C)'
          '3-D frame spacing W',      num2str(p.W3), num2str(p0.W3), 'm', 'ASSUMED - second frame for 3-D study'
          '3-D out-of-plane load Fz', [num2str(p.Fz3) ' at ' nodeNames{p.FzNode3}], [num2str(p0.Fz3) ' at ' nodeNames{p0.FzNode3}], 'kN', 'ASSUMED vehicle/impact load (notes)'
          'Poisson ratio nu',         num2str(p.nu), num2str(p0.nu), '-', 'Standard value for steel (G = E/2(1+nu))'
          'Column height H',          num2str(p.H), num2str(p0.H), 'm', 'ASSUMED - sketch has no dimensions'
          'Bay A-B',                  num2str(p.a), num2str(p0.a), 'm', 'ASSUMED - proportional to sketch'
          'Portal span C-D',          num2str(p.b), num2str(p0.b), 'm', 'ASSUMED - proportional to sketch'
          'Bay E-F',                  num2str(p.c), num2str(p0.c), 'm', 'ASSUMED - proportional to sketch'
          'Material grade',           p.material, p0.material, '-', matBasis(p.material)
          'Elastic modulus E',        num2str(p.E/1e6), num2str(p0.E/1e6), 'GPa', 'Standard value for carbon steel'
          'Yield strength fy',        num2str(p.fy/1e3), num2str(p0.fy/1e3), 'MPa', 'Min. yield of chosen grade'
          'Density rho',              num2str(p.rho), num2str(p0.rho), 'kg/m^3', 'Standard value for steel'
          'Main pipe size',           p.mainPipe, p0.mainPipe, '-', 'ASSUMED typical frame pipe; dims from ASME B36.10M'
          'Main pipe Do',             num2str(p.mainDo*1e3), num2str(p0.mainDo*1e3), 'mm', 'ASME B36.10M'
          'Main pipe t',              num2str(p.mainT*1e3), num2str(p0.mainT*1e3), 'mm', 'ASME B36.10M'
          'Brace pipe size',          p.bracePipe, p0.bracePipe, '-', 'ASSUMED typical brace; dims from ASME B36.10M'
          'Brace pipe Do',            num2str(p.braceDo*1e3), num2str(p0.braceDo*1e3), 'mm', 'ASME B36.10M'
          'Brace pipe t',             num2str(p.braceT*1e3), num2str(p0.braceT*1e3), 'mm', 'ASME B36.10M'
          'Buckling length factor K', num2str(p.Kbuck), num2str(p0.Kbuck), '-', 'Pin-ended member, Euler K = 1'
          'Braces present',           brc(p), brc(p0), '-', 'From your sketch (dashed lines)'
          'Brace connection',         p.braceType, p0.braceType, '-', 'ASSUMED pinned (axial only); rigid gives ~same'
          'AC, DF as rigid pipe',     onOff(p.endDiagFrame), onOff(p0.endDiagFrame), '-', 'From your new sketch (solid lines)'
          'Bottom member BE',         onOff(p.memberBE), onOff(p0.memberBE), '-', 'From your new sketch (continuous bottom line)'
          'Support types',            sup(p), sup(p0), '-', 'Fixed at A, B, E, F (as requested)'
          'Support model',            p.supportMode, p0.supportMode, '-', 'Rigid = ideal supports'
          'Spring k (translation)',   num2str(p.ks), num2str(p0.ks), 'kN/m', 'ASSUMED soil/flexible support, only if springs'
          'Spring k (rotation)',      num2str(p.kth), num2str(p0.kth), 'kNm/rad', 'ASSUMED base rotation spring (springs mode only)'
          'Drift limit H/x',          num2str(p.driftLimit), num2str(p0.driftLimit), '-', 'Rule of thumb H/200 - use your code'
          };
        for k = 1:size(R,1)
            if ~strcmp(R{k,2},R{k,3}), R{k,1} = ['* ' R{k,1}]; end
        end
        h.tblA.Data = R;
        h.tblA.ColumnName = {'Parameter','Current value','Default','Unit','Basis of default'};
        h.tblA.ColumnWidth = {170,260,260,70,'auto'};
    end

    function s = matBasis(name)
        k = find(strcmp(mats(:,1),name));
        if isempty(k), s = 'User-defined values'; else, s = mats{k,5}; end
    end

    function sc = autoScale()
        span = max(pf_range(model.nodes(:,1)),pf_range(model.nodes(:,2)));
        sc = 0.12*span / max(pf_max_defl(model,res,1),eps);   % includes sag between joints
        sc = 10^floor(log10(sc)) * round(sc/10^floor(log10(sc)));   % tidy number
    end

    function updateSummary()
        if isinf(model.ks), st = 'rigid'; else, st = sprintf('springs k = %g kN/m',model.ks); end
        if isempty(model.braceNames), bn = 'none'; else, bn = strjoin(model.braceNames,', '); end
        h.summary.Value = {
            sprintf('Braces           : %s  (%s connection)    Supports: %s',bn,model.braceType,st)
            sprintf('Drift at C       : u_C = %.4f mm  (H/%.0f)   allowable H/%g = %.2f mm  -> %s', ...
                res.uTop*1e3,model.H/abs(res.uTop),model.driftLimit,res.driftAllow*1e3,okNot(res.driftOK))
            sprintf('Lateral stiffness: K = P/u = %.3f kN/mm', res.Klat/1e3)
            sprintf('Max utilisation  : %.3f in %s (sigma = |N|/A + |M|/S)  -> %s', ...
                res.maxUtil,res.maxUtilMember,okNot(res.maxUtil <= 1))
            sprintf('Max N/Pcr        : %.3f in %s (Euler, K = %.2f)  -> %s', ...
                res.maxBuck,res.maxBuckMember,model.Kbuck,okNot(res.maxBuck <= 1))
            sprintf('Steel mass       : %.1f kg total, %.1f kg braces -> %.2f (kN/mm) per 100 kg', ...
                res.totalMass,res.braceMass,res.Klat/1e3/res.totalMass*100)
            sprintf('Equilibrium      : sum Fx = %.1e, sum Fy = %.1e, sum M = %.1e', res.eq)};
    end

    function updateTables()
        nN = size(model.nodes,1);
        D = cell(nN,5);
        for n = 1:nN
            u = res.U(3*n-2:3*n);
            D(n,:) = {model.names{n},sprintf('%.4f',u(1)*1e3),sprintf('%.4f',u(2)*1e3), ...
                sprintf('%.4e',u(3)),sprintf('%.5f',u(3)*180/pi)};
        end
        h.tblU.Data = D;
        h.tblU.ColumnName = {'Joint','u (mm)','v (mm)','Slope theta (rad)','Slope theta (deg)'};

        sn = find(any(model.support,2)).';
        D = cell(numel(sn),4);
        for k = 1:numel(sn)
            n = sn(k);  rr = res.R(3*n-2:3*n);  D{k,1} = model.names{n};
            for m = 1:3
                if model.support(n,m), D{k,m+1} = sprintf('%.3f',rr(m)); else, D{k,m+1} = '-'; end
            end
        end
        h.tblR.Data = D;
        h.tblR.ColumnName = {'Support','Rx (kN)','Ry (kN)','M (kNm)'};

        nE = numel(res.el);
        D = cell(nE,13);
        for e = 1:nE
            if model.etype(e) == 1, ty = 'Pipe'; elseif model.truss(e), ty = 'Brace (pin)'; else, ty = 'Brace (rigid)'; end
            if res.N(e) < 0, pc = sprintf('%.1f',res.Pcr(e)); br = sprintf('%.3f',res.buck(e));
            else, pc = '-'; br = '-'; end
            D(e,:) = {model.enames{e},ty,sprintf('%.3f',res.el(e).L),sprintf('%.3f',res.N(e)), ...
                sprintf('%.3f',res.V(e)),sprintf('%.3f',res.Mi(e)),sprintf('%.3f',res.Mj(e)), ...
                sprintf('%.2f',res.sig(e)/1e3),sprintf('%.3f',res.util(e)),pc,br, ...
                sprintf('%.1f',res.mass(e)),okNot(res.util(e) <= 1 && res.buck(e) <= 1)};
        end
        h.tblF.Data = D;
        h.tblF.ColumnName = {'Member','Type','L (m)','N (kN)','V (kN)','M_i (kNm)','M_j (kNm)', ...
            'sigma (MPa)','Util','Pcr (kN)','N/Pcr','Mass (kg)','Status'};
    end

    function showMatrix()
        if isempty(res), return; end
        e = find(strcmp(model.enames,h.elSel.Value),1);
        if isempty(e), e = 1; end
        lab = res.dofLabels;
        loc = {'u_i','v_i','th_i','u_j','v_j','th_j'};
        q = res.el(e);
        switch h.matSel.Value
            case 'Global K (all DOFs)',            M = res.Kt;          rl = lab;            cl = lab;
            case 'Reduced K_ff (free DOFs)',       M = res.Kff;         rl = lab(res.free);  cl = rl;
            case 'Element k'' (local)',            M = q.k;             rl = loc;            cl = loc;
            case 'Element k = T''k''T (global)',   M = q.kg;            rl = lab(q.dof);     cl = rl;
            otherwise,                             M = q.T;             rl = loc;            cl = lab(q.dof);
        end
        h.tblK.Data = arrayfun(@(x) sprintf('%.4g',x),M,'UniformOutput',false);
        h.tblK.RowName = rl;  h.tblK.ColumnName = cl;
        cla(ax2);
        Z = sign(M).*log10(1+abs(M));
        imagesc(ax2,Z);
        mx = max(abs(Z(:)));  if mx == 0, mx = 1; end
        ax2.CLim = [-mx mx];
        cm = [linspace(0.1,1,64)' linspace(0.3,1,64)' ones(64,1); ones(64,1) linspace(1,0.25,64)' linspace(1,0.15,64)'];
        colormap(ax2,cm);  colorbar(ax2);
        axis(ax2,'image');
        ax2.XTick = 1:numel(cl);  ax2.XTickLabel = cl;  ax2.XTickLabelRotation = 90;
        ax2.YTick = 1:numel(rl);  ax2.YTickLabel = rl;
        title(ax2,'sign(k) log_{10}(1+|k|)  - sparsity / coupling');
    end

    function add3Header(txt)
        r3 = r3 + 1;
        lh = uilabel(g3i,'Text',txt,'FontWeight','bold','FontColor',[0 0.3 0.6]);
        lh.Layout.Row = r3;  lh.Layout.Column = [1 2];
    end

    function f = add3Num(txt,val)
        r3 = r3 + 1;
        lh = uilabel(g3i,'Text',txt);
        lh.Layout.Row = r3;  lh.Layout.Column = 1;
        f = uieditfield(g3i,'numeric','Value',val,'ValueDisplayFormat','%.6g', ...
            'ValueChangedFcn',@(~,~)on3DChange());
        f.Layout.Row = r3;  f.Layout.Column = 2;
    end

    function c = add3Check(txt,val)
        r3 = r3 + 1;
        c = uicheckbox(g3i,'Text',txt,'Value',val,'ValueChangedFcn',@(~,~)on3DChange());
        c.Layout.Row = r3;  c.Layout.Column = [1 2];
    end

    function addHeader(txt)
        row = row + 1;
        lb = uilabel(gIn,'Text',txt,'FontWeight','bold','FontColor',[0 0.3 0.6]);
        lb.Layout.Row = row;  lb.Layout.Column = [1 2];
    end

    function f = addNum(txt,val,cb)
        if nargin < 3, cb = @onChange; end
        row = row + 1;
        lb = uilabel(gIn,'Text',txt);
        lb.Layout.Row = row;  lb.Layout.Column = 1;
        f = uieditfield(gIn,'numeric','Value',val,'ValueDisplayFormat','%.6g', ...
            'ValueChangedFcn',@(~,~)cb());
        f.Layout.Row = row;  f.Layout.Column = 2;
    end

    function [c1,c2] = addChecks(s1,s2,v)
        row = row + 1;
        c1 = uicheckbox(gIn,'Text',['Brace ' s1],'Value',v(1),'ValueChangedFcn',@(~,~)onChange());
        c1.Layout.Row = row;  c1.Layout.Column = 1;
        c2 = uicheckbox(gIn,'Text',['Brace ' s2],'Value',v(2),'ValueChangedFcn',@(~,~)onChange());
        c2.Layout.Row = row;  c2.Layout.Column = 2;
    end

    function d = addDrop(txt,items,val,cb)
        if nargin < 4, cb = @onChange; end
        row = row + 1;
        lb = uilabel(gIn,'Text',txt);
        lb.Layout.Row = row;  lb.Layout.Column = 1;
        d = uidropdown(gIn,'Items',items,'Value',val,'ValueChangedFcn',@(~,~)cb());
        d.Layout.Row = row;  d.Layout.Column = 2;
    end

    function addButton(txt,fn,col)
        row = row + 1;
        b = uibutton(gIn,'Text',txt,'ButtonPushedFcn',@(~,~)fn(), ...
            'BackgroundColor',col,'FontColor',[1 1 1],'FontWeight','bold');
        b.Layout.Row = row;  b.Layout.Column = [1 2];
    end

%% ===== advanced extension: member loads ====================================
    function autoFill()
        % fill the new tabs the first time they are opened (no empty plots)
        if tg.SelectedTab == tDy && isempty(dynRes)
            runModal();  runDynamic();
        elseif tg.SelectedTab == tV && isempty(h.tblV.Data)
            runValidation();
        elseif tg.SelectedTab == tSE
            drawEditorPreview();
        elseif tg.SelectedTab == tOS
            osInfoText();
        elseif tg.SelectedTab == tSP
            updateSprings();
        end
    end

%% ===== Spring supports tab
    function updateSprings()
        pf_spring_schematic(axSP);
        flex = ~isempty(model) && ~isinf(model.ks);
        if flex
            h.spMsg.Text = sprintf('Springs ON:  k = %g kN/m,  k_theta = %g kNm/rad', ...
                model.ks,model.kth);
            h.spMsg.FontColor = [0 0.4 0];
            h.spBtn.Text = 'Back to rigid supports';
        else
            h.spMsg.Text = 'Supports are rigid. The table fills in when spring supports are used.';
            h.spMsg.FontColor = [0.6 0.3 0];
            h.spBtn.Text = 'Use spring supports';
        end
        h.spTxt.Value = {
            'How a spring support works'
            ''
            '(a) A fixed support cannot move: u = v = theta = 0, so its'
            '    3 DOFs are removed from the stiffness matrix.'
            ''
            '(b) On a flexible foundation the support CAN move.'
            '    Each support gets three springs: k_x (horizontal),'
            '    k_y (vertical) and k_theta (rotation).'
            ''
            '1. The support DOFs stay in the system as unknowns'
            '   (sketch frame: 6 -> 18 DOFs).'
            '2. Each spring stiffness is added to its diagonal term:'
            '   K(i,i) = K(i,i) + k.'
            '3. Solve K U = F as usual.'
            '4. Each spring pushes back against the movement:'
            '   Rx = -k_x u,   Ry = -k_y v,   M = -k_theta theta.'
            ''
            'Effect: the frame sways more and the forces redistribute'
            'between members. Set the spring values in the left panel:'
            'Support model -> Flexible (springs).'};
        D = cell(0,7);
        if flex && ~isempty(res)
            for n = find(any(model.support,2)).'
                d = res.U(3*n-2:3*n);  r = model.support(n,:);
                kk = [model.ks model.ks model.kth].*r;
                D(end+1,:) = {model.names{n}, d(1)*1e3, d(2)*1e3, d(3), -kk(1)*d(1), -kk(2)*d(2), -kk(3)*d(3)}; %#ok<AGROW>
            end
        end
        h.spTbl.Data = D;
    end

    function useSprings()
        if strcmp(h.supMode.Value,'Rigid'), h.supMode.Value = 'Flexible (springs)';
        else, h.supMode.Value = 'Rigid'; end
        runAnalysis();
        updateSprings();
    end

    function goTab(which)
        switch which
            case 'dyn', tg.SelectedTab = tDy;  autoFill();
            case 'se',  tg.SelectedTab = tSE;  autoFill();
            case 'val', tg.SelectedTab = tV;   autoFill();
            case 'os',  tg.SelectedTab = tOS;  autoFill();
            case 'spr', tg.SelectedTab = tSP;  autoFill();
            case 'bmd'
                tg.SelectedTab = tD;  h.diagSel.Value = 'Bending moment M';  drawDiagram();
        end
    end

    function addMLoadRow()
        D = h.mloadTbl.Data;
        if isempty(D), D = cell(0,3); end
        h.mloadTbl.Data = [D; {'CD','Global Y',-5}];
        onChange();
    end

    function removeMLoadRow()
        D = h.mloadTbl.Data;
        if size(D,1) > 0, h.mloadTbl.Data = D(1:end-1,:); end
        onChange();
    end

    function updateNodeLists()
        nm = model.names;
        for dd = [h.dNode h.dMonN]
            v = dd.Value;
            dd.Items = nm;
            if any(strcmp(nm,v)), dd.Value = v; else, dd.Value = nm{model.topNode}; end
        end
    end

%% ===== dynamic analysis tab ================================================
    function addDHeader(txt)
        rD = rD + 1;
        lh = uilabel(gDi,'Text',txt,'FontWeight','bold','FontColor',[0 0.3 0.6]);
        lh.Layout.Row = rD;  lh.Layout.Column = [1 2];
    end

    function f = addDNum(txt,val)
        rD = rD + 1;
        lh = uilabel(gDi,'Text',txt);  lh.Layout.Row = rD;  lh.Layout.Column = 1;
        f = uieditfield(gDi,'numeric','Value',val,'ValueDisplayFormat','%.6g');
        f.Layout.Row = rD;  f.Layout.Column = 2;
    end

    function d = addDDrop(txt,items,val,cb)
        rD = rD + 1;
        lh = uilabel(gDi,'Text',txt);  lh.Layout.Row = rD;  lh.Layout.Column = 1;
        d = uidropdown(gDi,'Items',items,'Value',val);
        if ~isempty(cb), d.ValueChangedFcn = @(~,~)cb(); end
        d.Layout.Row = rD;  d.Layout.Column = 2;
    end

    function addDButton(txt,fn,col)
        rD = rD + 1;
        b = uibutton(gDi,'Text',txt,'ButtonPushedFcn',@(~,~)fn(), ...
            'BackgroundColor',col,'FontColor',[1 1 1],'FontWeight','bold');
        b.Layout.Row = rD;  b.Layout.Column = [1 2];
    end

    function ok = refreshModel()
        ok = false;
        try
            p = readParams();
            model = pf_build_model(p);
            res   = pf_solve(model);
            ok = true;
        catch err
            h.dTxt.Value = {'Error:',err.message};
        end
    end

    function runModal()
        if ~refreshModel(), return; end
        try
            modal = pf_modal(model,res,round(h.dNm.Value));
        catch err
            h.dTxt.Value = {'Modal analysis error:',err.message};  return
        end
        n = numel(modal.f);
        h.dMode.Items = arrayfun(@(k) sprintf('%d  (f = %.2f Hz)',k,modal.f(k)),1:n,'UniformOutput',false);
        h.dMode.Value = h.dMode.Items{1};
        drawMode();
        cla(axDy4);
        bar(axDy4,1:n,[modal.effX(:) modal.effY(:)]*100,'grouped');
        legend(axDy4,{'X (horizontal)','Y (vertical)'},'Location','best');
        xlabel(axDy4,'Mode');  ylabel(axDy4,'Effective modal mass (%)');  grid(axDy4,'on');
        title(axDy4,'Which modes a horizontal / vertical load excites');
        txt = {sprintf('%-5s %10s %10s %9s %9s','Mode','f (Hz)','T (s)','effX %','effY %')};
        for k = 1:n
            txt{end+1} = sprintf('%-5d %10.3f %10.4f %9.1f %9.1f',k,modal.f(k),modal.T(k), ...
                100*modal.effX(k),100*modal.effY(k)); %#ok<AGROW>
        end
        txt{end+1} = sprintf('Mass in X: %.1f kg (free joints), consistent mass', modal.massX*1000);
        txt{end+1} = sprintf('Contents: %s, extra joint mass %g kg',model.content,h.dMass.Value);
        txt{end+1} = 'Solved [K_ff]{phi} = w^2 [M_ff]{phi}, phi mass-normalised.';
        h.dTxt.Value = txt;
        tg.SelectedTab = tDy;
    end

    function drawMode()
        if isempty(modal), return; end
        k = find(strcmp(h.dMode.Items,h.dMode.Value),1);  if isempty(k), k = 1; end
        ph = modal.Phi(:,k);
        span = max(pf_range(model.nodes(:,1)),pf_range(model.nodes(:,2)));
        r2 = res;  r2.U = ph;  r2.wfac = 0;
        m2 = model;  m2.loads = 0*model.loads;  m2.wglob = 0*model.wglob;
        pf_plot_frame(axDy1,m2,r2,0.12*span/pf_max_defl(model,r2,0),1);
        title(axDy1,sprintf('Mode %d:  f = %.3f Hz,  T = %.4f s   (effective mass X %.0f %%, Y %.0f %%)', ...
            k,modal.f(k),modal.T(k),100*modal.effX(k),100*modal.effY(k)));
        legend(axDy1,'off');
    end

    function setVehiclePulse()
        if ~refreshModel(), return; end
        n = find(strcmp(h.dNode.Items,h.dNode.Value),1);
        dof = 3*n - 2 + strcmp(h.dDir.Value,'Y');
        if ~ismember(dof,res.free)
            h.dTxt.Value = {'The loaded joint is restrained in that direction: choose a free joint.'};  return
        end
        Fu = zeros(numel(res.U),1);  Fu(dof) = 1;
        u = zeros(size(Fu));  u(res.free) = res.Kff \ Fu(res.free);
        Kd = 1/u(dof);                          % kN/m at the impact point
        kv = h.dVk.Value;                       % vehicle crush stiffness (EN 1991-1-7: car 300 kN/m)
        if kv <= 0, h.dTxt.Value = {'Vehicle crush stiffness must be > 0.'}; return; end
        ke = 1/(1/kv + 1/Kd);                   % vehicle and frame act as springs in series
        m  = h.dVm.Value/1000;  v = h.dVv.Value/3.6;
        P0 = v*sqrt(m*ke);  td = pi*sqrt(m/ke);
        h.dP0.Value = round(P0,1);  h.dTd.Value = td;
        h.dSrc.Value = 'Joint force x f(t)';  h.dFun.Value = 'Half-sine pulse (vehicle impact)';
        h.dMonN.Value = h.dNode.Value;  h.dMonD.Value = h.dDir.Value;
        h.dT.Value = max(h.dT.Value,10*td);
        h.dTxt.Value = {
            'Elastic impact of the vehicle on the frame (energy balance):'
            sprintf('  k at %s (%s) = 1/u(unit load) = %.4g kN/m',h.dNode.Value,h.dDir.Value,Kd)
            sprintf('  vehicle crush stiffness k_v = %.4g kN/m (EN 1991-1-7 Annex C: car 300)',kv)
            sprintf('  in series: k = 1/(1/k_v + 1/k_frame) = %.4g kN/m',ke)
            sprintf('  m = %.0f kg = %.3f t,  v = %.1f km/h = %.2f m/s',h.dVm.Value,m,h.dVv.Value,v)
            sprintf('  1/2 m v^2 = 1/2 k d^2  ->  P0 = v sqrt(m k) = %.1f kN',P0)
            sprintf('  contact time t_d = pi sqrt(m/k) = %.4f s (half period)',td)
            sprintf('  kinetic energy = %.2f kJ',0.5*m*v^2)
            'Half-sine pulse set. Press "Run time history".'};
    end

    function runDynamic()
        if ~refreshModel(), return; end
        o = readParams().dyn;
        o.node = find(strcmp(h.dNode.Items,h.dNode.Value),1);
        o.monNode = find(strcmp(h.dMonN.Items,h.dMonN.Value),1);
        o.monDir = h.dMonD.Value;
        if strcmp(o.source,'Joint force x f(t)') && ~ismember(3*o.node-2+strcmp(o.dir,'Y'),res.free)
            h.dTxt.Value = {'The loaded joint is restrained in that direction: choose a free joint.'};  return
        end
        if o.Tend <= 0 || o.td <= 0 || o.zeta < 0
            h.dTxt.Value = {'Total time and t_d must be > 0, damping >= 0.'};  return
        end
        h.dTxt.Value = {'Running Newmark time integration ...'};  drawnow;
        try
            dynRes = pf_dynamic(model,res,o);
        catch err
            h.dTxt.Value = {'Time-history error:',err.message};  return
        end
        d = dynRes;  t = d.t;
        cla(axDy2);  hold(axDy2,'on');
        plot(axDy2,t,d.um*1e3,'-','Color',[0 0.35 0.75],'LineWidth',1.5);
        if ~d.isEQ
            yline(axDy2,d.ust*1e3,'--','static','Color',[0.4 0.4 0.4]);
        end
        [~,ip] = max(abs(d.um));
        plot(axDy2,t(ip),d.um(ip)*1e3,'o','MarkerFaceColor',[0.85 0.33 0.1],'MarkerEdgeColor','k');
        hold(axDy2,'off');  grid(axDy2,'on');
        xlabel(axDy2,'t (s)');  ylabel(axDy2,[d.monLabel ' (mm)']);
        if d.isEQ
            title(axDy2,sprintf('Response %s: peak %.3f mm at t = %.3f s',d.monLabel,d.peak*1e3,d.tpeak));
        else
            title(axDy2,sprintf('Response %s: peak %.3f mm, DAF = %.2f',d.monLabel,d.peak*1e3,d.DAF));
        end
        cla(axDy3);
        yyaxis(axDy3,'left');
        if d.isEQ
            plot(axDy3,t,d.ft*d.PGA,'-','LineWidth',1);  ylabel(axDy3,'a_g (g)');
        else
            plot(axDy3,t,d.ft,'-','LineWidth',1.2);  ylabel(axDy3,'f(t)');
        end
        yyaxis(axDy3,'right');
        plot(axDy3,t,d.Vb,'-','LineWidth',1.2);  ylabel(axDy3,'Base shear \Sigma R_x (kN)');
        grid(axDy3,'on');  xlabel(axDy3,'t (s)');
        title(axDy3,sprintf('Load history and base shear (peak %.1f kN)',max(abs(d.Vb))));
        cla(axDy4);
        b = bar(axDy4,[res.util*0 + abs(res.util) d.peakUtil]);  %#ok<NASGU>
        axDy4.XTick = 1:numel(model.enames);  axDy4.XTickLabel = model.enames;  axDy4.XTickLabelRotation = 60;
        legend(axDy4,{'Static load case','Dynamic peak'},'Location','best');
        ylabel(axDy4,'Stress utilisation \sigma/f_y');  xlabel(axDy4,'Member');  grid(axDy4,'on');
        title(axDy4,'Member utilisation: static vs dynamic envelope');
        h.dSlider.Limits = [0 t(end)];  h.dSlider.Value = d.tpeak;
        drawDynFrame(d.tpeak);
        [mu,iu] = max(d.peakUtil);
        txt = {d.src
            sprintf('Newmark (gamma 1/2, beta 1/4), dt = %.2e s, %d steps',d.dt,numel(t))
            sprintf('Rayleigh: zeta = %.1f %%, a0 = %.4g 1/s, a1 = %.4g s',100*d.zeta,d.a0,d.a1)
            sprintf('f1 = %.3f Hz (T1 = %.4f s)',d.f1,d.T1)
            sprintf('Peak %s = %.4f mm at t = %.4f s',d.monLabel,d.peak*1e3,d.tpeak)};
        if ~d.isEQ
            txt{end+1} = sprintf('Static value = %.4f mm  ->  DAF = %.3f',d.ust*1e3,d.DAF);
        end
        txt{end+1} = sprintf('Peak base shear = %.2f kN',max(abs(d.Vb)));
        txt{end+1} = sprintf('Max utilisation = %.3f in %s at t = %.3f s -> %s',mu,model.enames{iu},d.tUtil(iu),okNot(mu <= 1));
        txt{end+1} = sprintf('Drift limit H/%g = %.2f mm -> %s',model.driftLimit,res.driftAllow*1e3, ...
            okNot(d.peak <= res.driftAllow));
        h.dTxt.Value = txt;
        tg.SelectedTab = tDy;
    end

    function drawDynFrame(tt)
        if isempty(dynRes), return; end
        d = dynRes;
        [~,k] = min(abs(d.t - tt));
        h.dSlLbl.Text = sprintf('t = %.3f s',d.t(k));
        span = max(pf_range(model.nodes(:,1)),pf_range(model.nodes(:,2)));
        sc = 0.12*span/max(d.maxTrans,eps);
        sc = 10^floor(log10(sc)) * round(sc/10^floor(log10(sc)));
        r2 = res;  r2.U = d.U(:,k);  r2.wfac = d.wfac(k);
        m2 = model;  m2.loads = 0*model.loads;  m2.wglob = 0*model.wglob;
        if ~d.isEQ                                   % show the load at this instant
            Fn = reshape(d.Fp,3,[]).'*d.ft(k);
            if strcmp(d.src(1:2),'P0'), m2.loads = Fn;
            else, m2.loads = model.loads*d.ft(k);  m2.wglob = model.wglob*d.ft(k); end
        end
        pf_plot_frame(axDy1,m2,r2,sc,1);
        title(axDy1,sprintf('t = %.3f s  (x%g):  %s = %.3f mm',d.t(k),sc,d.monLabel,d.U(d.monDof,k)*1e3));
        legend(axDy1,'off');
    end

    function playDynamic()
        if isempty(dynRes), runDynamic(); end
        if isempty(dynRes), return; end
        tg.SelectedTab = tDy;
        for tt = linspace(0,dynRes.t(end),120)
            if ~isvalid(fig), return; end
            h.dSlider.Value = tt;  drawDynFrame(tt);  drawnow;  pause(0.02);
        end
    end

%% ===== structure editor tab ================================================
    function f = addSNum(txt,val,col)
        lh = uilabel(gSEi,'Text',txt);  lh.Layout.Row = rS;  lh.Layout.Column = col;
        f = uieditfield(gSEi,'numeric','Value',val,'ValueDisplayFormat','%.6g');
        f.Layout.Row = rS;  f.Layout.Column = col + 1;
    end

    function [t,rowT] = addSTable(txt,cols,fmt,~,addFn,delFn)
        rS = rS + 1;
        lh = uilabel(gSEi,'Text',txt,'FontWeight','bold','FontColor',[0 0.3 0.6]);
        lh.Layout.Row = rS;  lh.Layout.Column = [1 2];
        b = uibutton(gSEi,'Text','+ row','ButtonPushedFcn',@(~,~)addFn());  b.Layout.Row = rS;  b.Layout.Column = 3;
        b = uibutton(gSEi,'Text','- last row','ButtonPushedFcn',@(~,~)delFn());  b.Layout.Row = rS;  b.Layout.Column = 4;
        rS = rS + 1;
        t = uitable(gSEi,'ColumnName',cols,'RowName',{},'ColumnEditable',true,'ColumnFormat',fmt, ...
            'CellEditCallback',@(~,~)editorChanged());
        t.Layout.Row = rS;  t.Layout.Column = [1 4];
        rowT = rS;
    end

    function addSRow(key,rowData)
        D = h.(key).Data;  if isempty(D), D = cell(0,numel(rowData)); end
        if strcmp(key,'seN'), rowData{1} = sprintf('N%d',size(D,1)+1); end
        if strcmp(key,'seM'), rowData{1} = sprintf('M%d',size(D,1)+1); end
        h.(key).Data = [D; rowData];
        editorChanged();
    end

    function delSRow(key)
        D = h.(key).Data;
        if size(D,1) > 0, h.(key).Data = D(1:end-1,:); end
        editorChanged();
    end

    function cs = readEditor()
        cs.nodes = h.seN.Data;  cs.members = h.seM.Data;
        cs.jloads = h.seJ.Data;  cs.mloads = h.seW.Data;
        if isempty(cs.jloads), cs.jloads = cell(0,4); end
        if isempty(cs.mloads), cs.mloads = cell(0,3); end
    end

    function writeEditor(cs)
        h.seN.Data = cs.nodes;  h.seM.Data = cs.members;
        h.seJ.Data = cs.jloads;  h.seW.Data = cs.mloads;
        drawEditorPreview();
    end

    function editorChanged()
        drawEditorPreview();
        if strncmp(h.struct.Value,'Custom',6) && h.auto.Value, runAnalysis(); end
    end

    function drawEditorPreview()
        try
            q = pf_default_params();
            q.structure = 'Custom';  q.custom = readEditor();
            q.mainDo = h.mDo.Value/1e3;  q.mainT = h.mT.Value/1e3;
            q.braceDo = h.bDo.Value/1e3;  q.braceT = h.bT.Value/1e3;
            mm = pf_build_model(q);
            pf_plot_frame(axSE,mm,[],1);
            hold(axSE,'on');
            for e = 1:size(mm.elems,1)
                P = mean(mm.nodes(mm.elems(e,:),:),1);
                text(axSE,P(1),P(2),mm.enames{e},'Color',[0.45 0.1 0.6],'FontSize',8, ...
                    'HorizontalAlignment','center','BackgroundColor',[1 1 1 0.6]);
            end
            hold(axSE,'off');
            title(axSE,sprintf('%d nodes, %d members, %d DOF  (dashed = brace pipe)', ...
                size(mm.nodes,1),size(mm.elems,1),3*size(mm.nodes,1)));
            h.seMsg.Text = 'Structure OK. Press "Analyse this structure" (or pick Custom in the left panel).';
            h.seMsg.FontColor = [0 0.35 0];
        catch err
            h.seMsg.Text = ['Check the tables: ' err.message];
            h.seMsg.FontColor = [0.8 0 0];
        end
    end

    function generateStructure()
        g = struct('nb',h.seNb.Value,'nt',h.seNt.Value,'B',h.seB.Value,'Ht',h.seH.Value, ...
            'brace',h.seBr.Value,'wp',h.seWp.Value,'Fl',h.seFl.Value);
        if g.B <= 0 || g.Ht <= 0, h.seMsg.Text = 'Bay width and tier height must be positive.'; return; end
        writeEditor(pf_template(h.seTpl.Value,g));
        if strncmp(h.struct.Value,'Custom',6), runAnalysis(); end
    end

    function useCustom()
        h.struct.Value = 'Custom (Structure editor tab)';
        runAnalysis();
        tg.SelectedTab = tD;
    end

    function saveStructure()
        [f,pth] = uiputfile('*.mat','Save structure','Structure.mat');
        figure(fig);
        if isequal(f,0), return; end
        cs = readEditor();  %#ok<NASGU>
        save(fullfile(pth,f),'cs');
        h.seMsg.Text = ['Saved ' fullfile(pth,f)];
    end

    function loadStructure()
        [f,pth] = uigetfile('*.mat','Load structure');
        figure(fig);
        if isequal(f,0), return; end
        S = load(fullfile(pth,f));
        if ~isfield(S,'cs'), uialert(fig,'File has no structure "cs".','Load structure'); return; end
        writeEditor(S.cs);
    end

%% ===== validation tab ======================================================
    function runValidation()
        h.vTxt.Value = {'Running ...'};  drawnow;
        T = pf_validation_suite();
        showValidation(T);
        tg.SelectedTab = tV;
    end

    function showValidation(T)
        D = T;
        for k = 1:size(D,1)
            D{k,4} = sprintf('%.6g',T{k,4});  D{k,5} = sprintf('%.6g',T{k,5});
            D{k,6} = sprintf('%.4f',T{k,6});  D{k,7} = yesNo(T{k,7});
        end
        h.tblV.Data = D;
        h.tblV.ColumnName = {'Group','Case','Quantity','Reference','This tool','Error %','Pass'};
        h.tblV.ColumnWidth = {150,220,280,90,90,70,45};
        e = abs(cell2mat(T(:,6)));
        cla(axV);
        bar(axV,max(e,1e-8),'FaceColor',[0.47 0.67 0.19]);
        axV.YScale = 'log';  yline(axV,0.5,'r--','0.5 % tolerance');
        xlabel(axV,'Check number');  ylabel(axV,'|error| (%)');  grid(axV,'on');
        title(axV,'Difference from the reference solution');
        grp = unique(T(:,1),'stable');
        txt = {sprintf('%d of %d checks pass (max |error| = %.2e %%)',sum([T{:,7}]),size(T,1),max(e))};
        for k = 1:numel(grp)
            s = strcmp(T(:,1),grp{k});
            txt{end+1} = sprintf('  %-28s %2d checks, max |err| %.2e %%',grp{k},sum(s),max(e(s))); %#ok<AGROW>
        end
        txt = [txt, {'', 'Third-party check: open the OpenSees tab and click', ...
            '"Run OpenSees and compare" (static, modal and impact time history).'}];
        h.vTxt.Value = txt;
    end

    function compareOpenSees()
        if isempty(res), runAnalysis(); end
        [f,pth] = uigetfile('*.csv','OpenSees results written by the exported script');
        figure(fig);
        if isequal(f,0), return; end
        try
            md = pf_modal(model,res,6);
            C = pf_compare_opensees(model,res,md,fullfile(pth,f));
            hf = fullfile(pth,strrep(f,'_results.csv','_history.csv'));
            if ~strcmp(hf,fullfile(pth,f)) && exist(hf,'file')
                C = [C; pf_compare_opensees_dyn(model,currentDynamic(),hf)];
            end
        catch err
            uialert(fig,err.message,'OpenSees comparison');  return
        end
        showValidation(C);
        h.tblV.ColumnName = {'Group','Id','Quantity','OpenSees','This tool','Error %','Pass'};
        tg.SelectedTab = tV;
    end

%% ===== OpenSees tab ========================================================
    function cfg = osReadCfg()
        cfg = pf_opensees_defaults();
        cfg.python = strtrim(h.osPy.Value);  cfg.folder = strtrim(h.osDir.Value);
        cfg.base = matlab.lang.makeValidName(strtrim(h.osBase.Value));
        cfg.doStatic = h.osStat.Value;  cfg.doModal = h.osModal.Value;  cfg.doHist = h.osHist.Value;
        cfg.transf = h.osTransf.Value;  cfg.mass = h.osMass.Value;  cfg.doRayleigh = double(h.osRay.Value);
        cfg.system = h.osSys.Value;  cfg.numberer = h.osNum.Value;  cfg.eigen = h.osEig.Value;
        cfg.gamma = h.osGam.Value;  cfg.beta = h.osBet.Value;  cfg.tol = h.osTol.Value;
    end

    function osReset()
        c = pf_opensees_defaults();
        h.osStat.Value = c.doStatic;  h.osModal.Value = c.doModal;  h.osHist.Value = c.doHist;
        h.osTransf.Value = c.transf;  h.osMass.Value = c.mass;  h.osRay.Value = logical(c.doRayleigh);
        h.osSys.Value = c.system;  h.osNum.Value = c.numberer;  h.osEig.Value = c.eigen;
        h.osGam.Value = c.gamma;  h.osBet.Value = c.beta;  h.osTol.Value = c.tol;  h.osNm.Value = 6;
        osInfoText();
    end

    function osInfoText()
        if isempty(res), runAnalysis(); end
        if isempty(res), return; end
        c = osReadCfg();
        t = {sprintf('Model: %d joints, %d members, %d free DOF',size(model.nodes,1),size(model.elems,1),numel(res.free)), ...
            sprintf('Frame members -> elasticBeamColumn, braces (pinned) -> Truss')};
        if ~isinf(model.ks), t{end+1} = 'Flexible supports -> zeroLength springs'; end
        if c.doHist
            try
                [dr,o] = currentDynamic();
                t = [t, {'Time history (from Dynamic analysis tab):', ...
                    ['  ' dr.src], ...
                    sprintf('  dt = %.3g s, %d steps, T = %.3g s',dr.dt,numel(dr.t)-1,o.Tend), ...
                    sprintf('  Rayleigh zeta = %.3g %%: a0 = %.4g, a1 = %.4g',100*o.zeta,dr.a0,dr.a1), ...
                    sprintf('  Newmark gamma = %g, beta = %g',c.gamma,c.beta)}];
            catch err
                t{end+1} = ['Time history: ' err.message];
            end
        end
        if ~strcmp(c.transf,'Linear') || ~strncmp(c.mass,'Consistent',10) || ~c.doRayleigh || c.gamma ~= 0.5 || c.beta ~= 0.25
            t{end+1} = 'Note: settings differ from the app, so results will not match exactly.';
        end
        h.osInfo.Value = t;
    end

    function osDetect()
        h.osPy.Value = pf_find_python();
        osCheck();
    end

    function ok = osCheck()
        py = strtrim(h.osPy.Value);
        [st,out] = system(sprintf('"%s" -c "import openseespy.opensees as o; import openseespy; print(''OpenSeesPy found:'', o.__file__)"',py));
        ok = st == 0;
        if ok
            h.osLog.Value = [{['Python: ' py]}; splitlines(strtrim(out))];
        else
            h.osLog.Value = [{['Python: ' py]; 'OpenSeesPy is NOT installed for this Python.'; ...
                'Click "Install OpenSeesPy" (needs internet), or type the path of another Python.'}; splitlines(strtrim(out))];
        end
    end

    function osInstall()
        py = strtrim(h.osPy.Value);
        a = uiconfirm(fig,sprintf('Run "%s -m pip install openseespy"? This downloads OpenSeesPy from the internet (about 50 MB).',py), ...
            'Install OpenSeesPy','Options',{'Install','Cancel'},'DefaultOption',1,'CancelOption',2);
        if ~strcmp(a,'Install'), return; end
        h.osLog.Value = {'Installing OpenSeesPy, please wait ...'};  drawnow;
        [~,out] = system(sprintf('"%s" -m pip install openseespy',py));
        h.osLog.Value = splitlines(strtrim(out));
        osCheck();
    end

    function osBrowse()
        d = uigetdir(h.osDir.Value,'Folder for the OpenSees script and results');
        figure(fig);
        if ~isequal(d,0), h.osDir.Value = d; end
    end

    function osOpenFolder()
        d = h.osDir.Value;
        if ~exist(d,'dir'), mkdir(d); end
        if ispc, winopen(d); else, system(sprintf('open "%s"',d)); end
    end

    function [script,cfg,dr] = osWrite()
        script = '';  dr = [];  cfg = [];
        if isempty(res), runAnalysis(); end
        if isempty(res), return; end
        cfg = osReadCfg();
        if ~exist(cfg.folder,'dir'), mkdir(cfg.folder); end
        o = [];
        if cfg.doHist, [dr,o] = currentDynamic(); end
        script = fullfile(cfg.folder,[cfg.base '_opensees.py']);
        pf_export_opensees(model,res,script,round(h.osNm.Value),[cfg.base '_opensees_results.csv'],o,dr,cfg);
        h.status.Text = ['OpenSees script written: ' script];
        osInfoText();
        if nargout == 0, h.osLog.Value = {['Script written: ' script]}; end
    end

    function osShowScript()
        f = fullfile(strtrim(h.osDir.Value),[matlab.lang.makeValidName(strtrim(h.osBase.Value)) '_opensees.py']);
        if ~exist(f,'file'), osWrite(); end
        if exist(f,'file'), edit(f); end
    end

    function osRun()
        try
            [script,cfg,dr] = osWrite();
        catch err
            uialert(fig,err.message,'OpenSees');  return
        end
        if isempty(script), return; end
        rcsv = fullfile(cfg.folder,[cfg.base '_opensees_results.csv']);
        hcsv = fullfile(cfg.folder,[cfg.base '_opensees_history.csv']);
        if exist(rcsv,'file'), delete(rcsv); end
        if exist(hcsv,'file'), delete(hcsv); end
        h.osLog.Value = {'Running OpenSees ...'};  drawnow;
        tic;  [st,out] = system(sprintf('"%s" "%s"',cfg.python,script));  tr = toc;
        lines = splitlines(strtrim(out));
        h.osLog.Value = [{sprintf('> "%s" "%s"   (%.1f s)',cfg.python,script,tr)}; lines];
        if st ~= 0
            msg = 'OpenSees did not run.';
            if contains(out,'No module named')
                msg = [msg ' OpenSeesPy is not installed: click "Install OpenSeesPy".'];
            end
            uialert(fig,[msg newline newline strjoin(lines(max(1,end-4):end),newline)],'OpenSees');  return
        end
        try
            md = pf_modal(model,res,max(6,round(h.osNm.Value)));
            C = cell(0,7);
            if exist(rcsv,'file'), C = pf_compare_opensees(model,res,md,rcsv); end
            if cfg.doHist && exist(hcsv,'file'), C = [C; pf_compare_opensees_dyn(model,dr,hcsv)]; end
        catch err
            uialert(fig,err.message,'OpenSees comparison');  return
        end
        if isempty(C), uialert(fig,'OpenSees ran but wrote no results.','OpenSees');  return; end
        for k = 1:size(C,1)
            if ~strcmp(C{k,3},'time of peak (s)'), C{k,7} = abs(C{k,6}) < cfg.tol; end
        end
        % table
        D = C;  D(:,1) = strrep(D(:,1),'OpenSees - ','');
        D(:,7) = cellfun(@yesNo,D(:,7),'UniformOutput',false);
        h.osTbl.Data = D;
        h.osTbl.ColumnName = {'Kind','Joint / member','Quantity','OpenSees','This app','Error %','Pass'};
        e = abs(cell2mat(C(:,6)));
        grp = unique(C(:,1),'stable');
        sm = {sprintf('OpenSees vs this app: %d of %d values pass (tolerance %.3g %%), max |error| = %.2e %%', ...
            sum([C{:,7}]),size(C,1),cfg.tol,max(e))};
        for k = 1:numel(grp)
            sl = strcmp(C(:,1),grp{k});
            sm{end+1} = sprintf('   %-26s %4d values   max |err| = %.2e %%',strrep(grp{k},'OpenSees - ',''),sum(sl),max(e(sl))); %#ok<AGROW>
        end
        h.osLog.Value = [sm(:); {''}; h.osLog.Value];
        % plots
        cla(axOs2);  bar(axOs2,max(e,1e-12),'FaceColor',[0.47 0.67 0.19]);
        axOs2.YScale = 'log';
        yline(axOs2,cfg.tol,'r--',sprintf('tolerance %.3g %%',cfg.tol),'LabelVerticalAlignment','bottom', ...
            'LabelHorizontalAlignment','left');
        xlabel(axOs2,'Value number');  ylabel(axOs2,'|error| (%)');  grid(axOs2,'on');
        title(axOs2,'Error, OpenSees vs app');
        cla(axOs1);  legend(axOs1,'off');
        if cfg.doHist && exist(hcsv,'file')
            H = readmatrix(hcsv);
            plot(axOs1,dr.t,dr.um*1e3,'b-','LineWidth',2.5);  hold(axOs1,'on');
            plot(axOs1,H(:,1),H(:,1+dr.monDof)*1e3,'r--','LineWidth',1.5);  hold(axOs1,'off');
            legend(axOs1,{sprintf('This app: peak %.4f mm',dr.peak*1e3), ...
                sprintf('OpenSees: peak %.4f mm',max(abs(H(:,1+dr.monDof)))*1e3)},'Location','best');
            xlabel(axOs1,'t (s)');  ylabel(axOs1,[dr.monLabel ' (mm)']);  grid(axOs1,'on');
            title(axOs1,[dr.monLabel '(t): app vs OpenSees']);
            if dr.tpeak > 0, xlim(axOs1,[0 min(dr.t(end),10*dr.tpeak)]); end
        else
            sl = strcmp(C(:,1),'OpenSees - disp');
            if any(sl)
                x = cell2mat(C(sl,4));  y = cell2mat(C(sl,5));
                plot(axOs1,x*1e3,y*1e3,'bo','MarkerFaceColor','b');  hold(axOs1,'on');
                lim = [min([x;y]) max([x;y])]*1e3;  plot(axOs1,lim,lim,'r--');  hold(axOs1,'off');
                xlabel(axOs1,'OpenSees (mm or mrad)');  ylabel(axOs1,'This app');  grid(axOs1,'on');
                title(axOs1,'Static displacements');
            end
        end
        h.status.Text = sprintf('OpenSees: %d of %d values pass.',sum([C{:,7}]),size(C,1));
    end

    function addOHeader(txt)
        rO = rO + 1;
        lb = uilabel(gOi,'Text',txt,'FontWeight','bold','FontColor',[0 0.3 0.6]);
        lb.Layout.Row = rO;  lb.Layout.Column = [1 2];
    end

    function c = addOCheck(txt,v)
        rO = rO + 1;
        c = uicheckbox(gOi,'Text',txt,'Value',v,'ValueChangedFcn',@(~,~)osInfoText());
        c.Layout.Row = rO;  c.Layout.Column = [1 2];
    end

    function c = addONum(txt,v)
        rO = rO + 1;
        lb = uilabel(gOi,'Text',txt);  lb.Layout.Row = rO;  lb.Layout.Column = 1;
        c = uieditfield(gOi,'numeric','Value',v,'ValueChangedFcn',@(~,~)osInfoText());
        c.Layout.Row = rO;  c.Layout.Column = 2;
    end

    function c = addOText(txt,v)
        rO = rO + 1;
        lb = uilabel(gOi,'Text',txt);  lb.Layout.Row = rO;  lb.Layout.Column = 1;
        c = uieditfield(gOi,'text','Value',v);
        c.Layout.Row = rO;  c.Layout.Column = 2;
    end

    function c = addODrop(txt,items,v)
        rO = rO + 1;
        lb = uilabel(gOi,'Text',txt);  lb.Layout.Row = rO;  lb.Layout.Column = 1;
        c = uidropdown(gOi,'Items',items,'Value',v,'ValueChangedFcn',@(~,~)osInfoText());
        c.Layout.Row = rO;  c.Layout.Column = 2;
    end

%% ===== exports =============================================================
    function exportOpenSees()
        if isempty(res), runAnalysis(); end
        if isempty(res), return; end
        [f,pth] = uiputfile('*.py','Save OpenSees script','PipeFrame_opensees.py');
        figure(fig);
        if isequal(f,0), return; end
        [~,b] = fileparts(f);
        try
            [dr,o] = currentDynamic();
            pf_export_opensees(model,res,fullfile(pth,f),round(h.dNm.Value),[b '_results.csv'],o,dr);
        catch err
            uialert(fig,err.message,'Export OpenSees');  return
        end
        h.status.Text = sprintf(['OpenSees script written (static + modal + time history). ' ...
            'Run: python "%s" -> %s_results.csv and %s_history.csv'],fullfile(pth,f),b,b);
    end

    function [dr,o] = currentDynamic()
        % time history with the settings of the Dynamic analysis tab
        o = readParams().dyn;
        o.node = find(strcmp(h.dNode.Items,h.dNode.Value),1);
        o.monNode = find(strcmp(h.dMonN.Items,h.dMonN.Value),1);  o.monDir = h.dMonD.Value;
        dr = pf_dynamic(model,res,o);  o.dtUsed = dr.dt;
    end

end

function D = loadCell(tbl,nodeNames)
% numeric load table [joint Fx Fy M] -> cell data for the uitable
D = cell(size(tbl,1),4);
for k = 1:size(tbl,1)
    D(k,:) = {nodeNames{tbl(k,1)},tbl(k,2),tbl(k,3),tbl(k,4)};
end
end

function s = loadStr(tbl,nodeNames)
parts = cell(1,size(tbl,1));
for k = 1:size(tbl,1)
    parts{k} = sprintf('%s: %g, %g, %g',nodeNames{tbl(k,1)},tbl(k,2:4));
end
s = strjoin(parts,' | ');
end

function s = stiffStr(F,u)
if F == 0 || u == 0, s = '- (no Fz)'; else, s = sprintf('%.2f kN/mm',F/u/1e3); end
end

function v = pickItem(dd,val)
if any(strcmp(dd.Items,val)), v = val; else, v = 'Custom'; end
end

function s = onOff(b)
if b, s = 'on'; else, s = 'off'; end
end

function s = okNot(b)
if b, s = 'OK'; else, s = 'NOT OK'; end
end

function s = yesNo(b)
if b, s = 'Yes'; else, s = 'No'; end
end


%% 
%% Hand calculation (PipeFrameAdvanced('report'))
%%

function pf_hand_calculation()
%PF_HAND_CALCULATION (local function)
% Full step-by-step matrix stiffness calculation of the braced pipe frame
% (default data: P = 100 kN at C, 6" Sch40 frame, 3" Sch40 braces).
% Prints everything to the Command Window, writes Hand_Calculation_Report.txt
% and saves the deformed-shape, comparison and brace-position figures.
    folder = fileparts(mfilename('fullpath'));
    if isempty(folder), folder = pwd; end

    p     = pf_default_params();
    model = pf_build_model(p);
    res   = pf_solve(model);
    txt   = pf_report(model,res);

    %% configuration comparison
    C = pf_compare(p);
    L2 = repmat('-',1,96);
    txt = [txt sprintf('\n11. COMPARISON OF BRACING CONFIGURATIONS (same sections, total Fx = %g kN)\n%s\n',sum(p.loadTable(:,2)),L2)];
    txt = [txt sprintf('%-20s%12s%12s%10s%12s%14s%10s%8s\n','Configuration','u_C (mm)','K (kN/mm)', ...
        'K/K0','Brace kg','dK/kg','Util','Drift')];
    okTxt = {'NO','OK'};
    for k = 1:numel(C.name)
        txt = [txt sprintf('%-20s%12.3f%12.2f%10.1f%12.1f%14.1f%10.3f%8s\n',C.name{k},C.uTop(k)*1e3, ...
            C.Klat(k)/1e3,C.gain(k),C.braceMass(k),C.eff(k),C.maxUtil(k),okTxt{C.driftOK(k)+1})]; %#ok<AGROW>
    end

    fprintf('%s',txt);
    fid = fopen(fullfile(folder,'Hand_Calculation_Report.txt'),'w','n','UTF-8');
    fprintf(fid,'%s',txt);  fclose(fid);

    %% figures
    f1 = figure('Name','Deformed shape','Color','w','Position',[80 80 1000 520]);
    ax = axes(f1);
    ut = res.U;  ut(3:3:end) = 0;
    pf_plot_frame(ax,model,res,round(0.12*14/max(abs(ut))));
    exportgraphics(f1,fullfile(folder,'Fig1_Deformed_Shape.png'),'Resolution',200);

    f2 = figure('Name','Comparison','Color','w','Position',[100 100 1100 420]);
    tl = tiledlayout(f2,1,2);
    a1 = nexttile(tl);  bar(a1,C.uTop*1e3);  yline(a1,C.driftAllow*1e3,'r--','H/200');
    set(a1,'XTickLabel',C.name,'YScale','log');  ylabel(a1,'Drift u_C (mm)');  grid(a1,'on');
    a2 = nexttile(tl);  bar(a2,C.Klat/1e3);
    set(a2,'XTickLabel',C.name);  ylabel(a2,'Lateral stiffness (kN/mm)');  grid(a2,'on');
    exportgraphics(f2,fullfile(folder,'Fig2_Configuration_Comparison.png'),'Resolution',200);

    fprintf('\nReport and figures saved in: %s\n',folder);
end


%% ==================================================================
%% Input data and presets
%%
function p = pf_default_params()
%PF_DEFAULT_PARAMS  Default input data for the braced pipe frame.
%   Units used everywhere in the solver: kN, m, rad  (stress in kN/m^2).
%
%   Frame (from the sketch):
%
%            C ______________________ D
%           /|\                    /|\
%          / | \      X-brace     / | \
%         /  |   \     BD+CE    /   |  \
%        A---B        (gap)         E---F
%      fixed fixed               fixed fixed
%
%   Main pipe members (solid) : AB, BC, CD, DE, EF   (rigid joints)
%   Diagonal braces (dashed)  : AC, BD, CE, DF

% geometry (m)
p.H = 4.0;          % column height  (B-C and E-D)
p.a = 4.0;          % bay A-B
p.b = 6.0;          % portal span C-D (= B-E)
p.c = 4.0;          % bay E-F

%  material (ASTM A36 structural steel; can be changed in GUI or picked a preset)
p.material = 'ASTM A36';
p.E   = 200e6;      % elastic modulus  kN/m^2  (200 GPa)
p.fy  = 250e3;      % yield strength   kN/m^2  (250 MPa)
p.rho = 7850;       % density          kg/m^3

% pipe sections (m), ASME B36.10M sizes
p.mainPipe  = 'NPS 6 Sch 40';
p.mainDo  = 0.1683;  p.mainT  = 0.00711;   % 6" Sch 40  (168.3 x 7.11)
p.bracePipe = 'NPS 3 Sch 40';
p.braceDo = 0.0889;  p.braceT = 0.00549;   % 3" Sch 40  ( 88.9 x 5.49)
p.Kbuck   = 1.0;                           % effective length factor for Euler buckling

% bracing layout  [AC  BD  CE  DF]
p.braces     = [true true true true];
p.braceType  = 'Pinned';   % 'Pinned' (axial-only truss) or 'Rigid' (frame element)
p.braceAlpha = 1.0;        % top end of brace BD at C + alpha*(D-C); 1 = at joint D
p.endDiagFrame = true;     % AC and DF are rigid pipe members (solid lines in the sketch)
p.memberBE     = true;     % bottom member B-E, rigid pipe (continuous bottom line in the sketch)

% supports, one per joint A..F:  'Fixed' (u, v, theta restrained) or 'Free'
p.supTypes    = {'Fixed','Fixed','Free','Free','Fixed','Fixed'};
p.supportMode = 'Rigid';   % 'Rigid' or 'Flexible (springs)'
p.ks          = 5e4;       % translational spring stiffness for flexible supports (kN/m)
p.kth         = 1e4;       % rotational spring stiffness for flexible fixed supports (kNm/rad)

% joint loads, one row per load: [joint (1=A..6=F)  Fx (kN)  Fy (kN)  M (kNm)]
p.loadTable = [3 100 0 0];  % P = 100 kN horizontal at C (from the sketch)

% 3-D model: two identical frames at Z = 0 and Z = W
p.W3        = 4.0;          % frame spacing (m)
p.Fz3       = 50;           % out-of-plane (vehicle) load (kN)
p.FzNode3   = 3;            % joint of the front frame that receives Fz (3 = C)
p.nu        = 0.3;          % Poisson ratio -> G = E/(2(1+nu)), J = 2I for a pipe
p.ties3     = true;         % transverse pipes C-C' and D-D'
p.planBrace3 = false;       % roof plan braces C-D' and D-C'
p.sideBrace3 = false;       % end-plane braces B-C' and E-D'
p.loadBoth3  = false;       % apply the in-plane load table to both frames

% serviceability
p.driftLimit = 200;        % allowable drift = H / driftLimit

% ---- advanced extension ---------------------------------------------------
p.structure = 'Braced pipe frame (sketch)';
% distributed member loads {member, direction, w (kN/m)}; 0 = no load (the
% default keeps the hand-calculation case: only P = 100 kN at C)
p.memLoadTable = {'CD','Global Y',0};
p.selfWeight = false;      % add the weight of pipe steel + contents as a UDL
p.content    = 'Empty';    % pipe contents: also adds mass in the dynamic analysis
p.jointMass  = 0;          % extra lumped mass (kg) at every free joint (valves, equipment)

% dynamic analysis
p.dyn = struct('nModes',6,'zeta',0.02,'source','Joint force x f(t)','node',3,'dir','X', ...
    'P0',100,'func','Half-sine pulse (vehicle impact)','td',0.05,'freq',5,'PGA',0.3, ...
    'vehMass',1500,'vehSpeed',30,'vehK',300,'Tend',1.0,'dt',0);   % vehK: EN 1991-1-7 Annex C, car

% custom structure (Structure editor tab), starts as a 3-bay, 2-tier pipe rack
p.custom = pf_template('Multi-bay pipe rack',struct('nb',3,'nt',2,'B',6,'Ht',4, ...
    'brace','X-brace end bays','wp',-8,'Fl',20));
end

function cs = pf_template(name,g)
%PF_TEMPLATE  Ready-made structures for the Structure editor.
%   g: nb (bays / panels), nt (tiers), B (bay width), Ht (tier height),
%      brace (bracing pattern), wp (pipe line load on beams, kN/m),
%      Fl (lateral load per tier, kN, applied at the left column line)
cs.nodes = cell(0,4);  cs.members = cell(0,5);  cs.jloads = cell(0,4);  cs.mloads = cell(0,3);
nb = max(1,round(g.nb));  nt = max(1,round(g.nt));  B = g.B;  Ht = g.Ht;
switch name
    case {'Multi-bay pipe rack','Portal frame'}
        if strcmp(name,'Portal frame'), nb = 1; nt = 1; end
        nm = @(c,r) sprintf('N%d%d',c,r);
        for r = 0:nt
            for c = 0:nb
                if r == 0, sp = 'Fixed'; else, sp = 'Free'; end
                cs.nodes(end+1,:) = {nm(c,r),c*B,r*Ht,sp};
            end
        end
        for r = 1:nt                                         % columns and beams
            for c = 0:nb
                cs.members(end+1,:) = {sprintf('C%d%d',c,r),nm(c,r-1),nm(c,r),'Main pipe','Rigid'};
            end
            for c = 1:nb
                bn = sprintf('B%d%d',c,r);
                cs.members(end+1,:) = {bn,nm(c-1,r),nm(c,r),'Main pipe','Rigid'};
                if g.wp ~= 0, cs.mloads(end+1,:) = {bn,'Global Y',g.wp}; end
            end
            if g.Fl ~= 0, cs.jloads(end+1,:) = {nm(0,r),g.Fl,0,0}; end
            for c = 1:nb                                      % bracing
                use = false;
                switch g.brace
                    case 'X-brace end bays',   use = (c == 1 || c == nb);  x = true;
                    case 'X-brace all bays',   use = true;  x = true;
                    case 'Diagonal every bay', use = true;  x = false;
                end
                if use
                    cs.members(end+1,:) = {sprintf('D%d%da',c,r),nm(c-1,r-1),nm(c,r),'Brace pipe','Pinned'};
                    if x
                        cs.members(end+1,:) = {sprintf('D%d%db',c,r),nm(c,r-1),nm(c-1,r),'Brace pipe','Pinned'};
                    end
                end
            end
        end
    case 'Pipe bridge truss (Pratt)'
        % nb panels of width B, depth Ht; pin at left, roller at right
        for c = 0:nb
            if c == 0, sp = 'Pin'; elseif c == nb, sp = 'Roller (v restrained)'; else, sp = 'Free'; end
            cs.nodes(end+1,:) = {sprintf('L%d',c),c*B,0,sp};
        end
        for c = 0:nb, cs.nodes(end+1,:) = {sprintf('U%d',c),c*B,Ht,'Free'}; end
        for c = 1:nb
            cs.members(end+1,:) = {sprintf('BC%d',c),sprintf('L%d',c-1),sprintf('L%d',c),'Main pipe','Rigid'};
            cs.members(end+1,:) = {sprintf('TC%d',c),sprintf('U%d',c-1),sprintf('U%d',c),'Main pipe','Rigid'};
            if g.wp ~= 0, cs.mloads(end+1,:) = {sprintf('BC%d',c),'Global Y',g.wp}; end
            if c <= nb/2
                cs.members(end+1,:) = {sprintf('DG%d',c),sprintf('U%d',c-1),sprintf('L%d',c),'Brace pipe','Pinned'};
            else
                cs.members(end+1,:) = {sprintf('DG%d',c),sprintf('L%d',c-1),sprintf('U%d',c),'Brace pipe','Pinned'};
            end
        end
        for c = 0:nb
            cs.members(end+1,:) = {sprintf('V%d',c),sprintf('L%d',c),sprintf('U%d',c),'Main pipe','Rigid'};
        end
        if g.Fl ~= 0, cs.jloads(end+1,:) = {sprintf('U%d',0),g.Fl,0,0}; end
    case 'T-support (cantilever pipe support)'
        a = B/2;
        cs.nodes = {'Base',0,0,'Fixed'; 'Top',0,Ht,'Free'; 'Left',-a,Ht,'Free'; 'Right',a,Ht,'Free'};
        cs.members = {'Post','Base','Top','Main pipe','Rigid'; 'ArmL','Left','Top','Main pipe','Rigid';
                      'ArmR','Top','Right','Main pipe','Rigid'};
        cs.jloads = {'Left',0,-abs(g.wp)*B/2,0; 'Right',0,-abs(g.wp)*B/2,0; 'Top',g.Fl,0,0};
    case 'Copy of braced pipe frame (sketch)'
        p = pf_default_params();          % (its custom part is a pipe rack: no recursion)
        m = pf_build_model(p);
        sn = {'Free','Fixed'};
        for n = 1:size(m.nodes,1)
            cs.nodes(end+1,:) = {m.names{n},m.nodes(n,1),m.nodes(n,2),sn{all(m.support(n,:))+1}};
        end
        for e = 1:size(m.elems,1)
            if m.etype(e) == 1, sc = 'Main pipe'; else, sc = 'Brace pipe'; end
            if m.truss(e), cn = 'Pinned'; else, cn = 'Rigid'; end
            cs.members(end+1,:) = {m.enames{e},m.names{m.elems(e,1)},m.names{m.elems(e,2)},sc,cn};
        end
        cs.jloads = {'C',100,0,0};
    otherwise
        error('Unknown template "%s".',name);
end
if isempty(cs.jloads), cs.jloads = {cs.nodes{end,1},0,0,0}; end
if isempty(cs.mloads), cs.mloads = {cs.members{1,1},'Global Y',0}; end
end

function [pipes,mats] = pf_presets()
%PF_PRESETS  Standard pipe sizes and material grades offered in the GUI.
%   pipes : {name, Do (mm), t (mm)}        - ASME B36.10M carbon-steel pipe
%   mats  : {name, E (GPa), fy (MPa), rho (kg/m^3), basis}
pipes = {
    'NPS 1-1/2 Sch 40',   48.3,  3.68
    'NPS 1-1/2 Sch 80',   48.3,  5.08
    'NPS 2 Sch 40',       60.3,  3.91
    'NPS 2 Sch 80',       60.3,  5.54
    'NPS 2-1/2 Sch 40',   73.0,  5.16
    'NPS 2-1/2 Sch 80',   73.0,  7.01
    'NPS 3 Sch 40',       88.9,  5.49
    'NPS 3 Sch 80',       88.9,  7.62
    'NPS 4 Sch 40',      114.3,  6.02
    'NPS 4 Sch 80',      114.3,  8.56
    'NPS 5 Sch 40',      141.3,  6.55
    'NPS 5 Sch 80',      141.3,  9.53
    'NPS 6 Sch 40',      168.3,  7.11
    'NPS 6 Sch 80',      168.3, 10.97
    'NPS 8 Sch 40',      219.1,  8.18
    'NPS 8 Sch 80',      219.1, 12.70
    'NPS 10 Sch 40',     273.0,  9.27
    'NPS 10 Sch 80',     273.0, 15.09
    'NPS 12 Sch 40',     323.8, 10.31
    'NPS 12 Sch 80',     323.8, 17.48 };

mats = {
    'ASTM A36',              200, 250, 7850, 'ASTM A36 min. yield 250 MPa'
    'ASTM A53 / A106 Gr.B',  200, 241, 7850, 'Pipe grade, min. yield 35 ksi = 241 MPa'
    'API 5L Gr.B',           200, 245, 7850, 'Line pipe, min. yield 245 MPa'
    'API 5L X42',            200, 290, 7850, 'Line pipe, min. yield 290 MPa'
    'API 5L X52',            200, 359, 7850, 'Line pipe, min. yield 359 MPa'
    'EN S235',               210, 235, 7850, 'EN 10025, E = 210 GPa (EC3)'
    'EN S275',               210, 275, 7850, 'EN 10025, E = 210 GPa (EC3)'
    'EN S355',               210, 355, 7850, 'EN 10025, E = 210 GPa (EC3)'
    'Stainless 304',         193, 205, 8000, 'ASTM A312 TP304, 0.2% proof 205 MPa' };
end


%% 
%% Section, element, model
%% 
function sec = pf_section(Do,t)
%PF_SECTION  Properties of a circular hollow (pipe) section.
%   Di = Do - 2t
%   A  = pi/4  (Do^2 - Di^2)
%   I  = pi/64 (Do^4 - Di^4)
%   S  = I / (Do/2)          elastic section modulus
%   r  = sqrt(I/A)           radius of gyration
if t <= 0 || t >= Do/2
    error('pf_section:thickness','Wall thickness must satisfy 0 < t < Do/2.');
end
Di = Do - 2*t;
A  = pi/4  * (Do^2 - Di^2);
I  = pi/64 * (Do^4 - Di^4);
sec = struct('Do',Do,'t',t,'Di',Di,'A',A,'I',I,'S',I/(Do/2),'r',sqrt(I/A));
end

function [k,T] = pf_element(E,A,I,L,c,s,isTruss)
%PF_ELEMENT  2-D frame element: local stiffness k' (6x6) and transformation T.
%   Local DOFs: [u_i v_i th_i u_j v_j th_j]
%   isTruss = true -> pin-ended brace, only axial stiffness EA/L.
a = E*A/L;
if isTruss
    b1 = 0; b2 = 0; b3 = 0; b4 = 0;
else
    b1 = 12*E*I/L^3;  b2 = 6*E*I/L^2;  b3 = 4*E*I/L;  b4 = 2*E*I/L;
end
k = [ a    0    0   -a    0    0
      0   b1   b2    0  -b1   b2
      0   b2   b3    0  -b2   b4
     -a    0    0    a    0    0
      0  -b1  -b2    0   b1  -b2
      0   b2   b4    0  -b2   b3 ];
R = [ c s 0; -s c 0; 0 0 1 ];
T = blkdiag(R,R);
end

function model = pf_build_model(p)
%PF_BUILD_MODEL  Build nodes, members, supports and loads from parameters p.
%   p.structure = 'Braced pipe frame (sketch)'  -> the frame of the sketch
%               = 'Custom (Structure editor tab)' -> tables in p.custom
%   Both give the same model struct, so every analysis works on both.
if isfield(p,'structure') && strncmpi(p.structure,'Custom',6)
    [nodes,names,elems,enames,etype,truss,support,loads] = pf_custom_topology(p.custom);
    isCustom = true;
else
    [nodes,names,elems,enames,etype,truss,support,loads] = pf_sketch_topology(p);
    isCustom = false;
end
nN = size(nodes,1);  nE = size(elems,1);

mainSec  = pf_section(p.mainDo,p.mainT);
braceSec = pf_section(p.braceDo,p.braceT);
model.A = zeros(nE,1);  model.I = zeros(nE,1);  model.S = zeros(nE,1);  model.Di = zeros(nE,1);
for e = 1:nE
    if etype(e) == 1, sec = mainSec; else, sec = braceSec; end
    model.A(e) = sec.A;  model.I(e) = sec.I;  model.S(e) = sec.S;  model.Di(e) = sec.Di;
end

% ---- distributed member loads (per unit length of the member) ----------
wglob = zeros(nE,2);                        % [wX wY] global components, kN/m
ML = p.memLoadTable;
if isfield(p,'structure') && isCustom, ML = p.custom.mloads; end
for k = 1:size(ML,1)
    w = ML{k,3};
    if isempty(w) || ~isnumeric(w) || ~isfinite(w), error('Member load row %d: w must be a number.',k); end
    if w == 0, continue; end
    e = find(strcmpi(enames,strtrim(ML{k,1})),1);
    if isempty(e)
        error('Member load row %d: unknown member "%s". Members are: %s',k,ML{k,1},strjoin(enames,', '));
    end
    d = nodes(elems(e,2),:) - nodes(elems(e,1),:);  c = d(1)/norm(d);  s = d(2)/norm(d);
    switch ML{k,2}
        case 'Global Y',              g = [0 w];
        case 'Global X',              g = [w 0];
        case 'Local (perpendicular)', g = [-s*w c*w];
        case 'Local (axial)',         g = [c*w s*w];
        otherwise, error('Member load row %d: unknown direction "%s".',k,ML{k,2});
    end
    wglob(e,:) = wglob(e,:) + g;
end

% ---- self-weight of steel + contents, mass per unit length -------------
[cNames,cRho] = pf_contents();
rhoC = 0;
if isfield(p,'content')
    kc = find(strcmp(cNames,p.content),1);
    if ~isempty(kc), rhoC = cRho(kc); end
end
mbar = zeros(nE,1);                          % kg/m
for e = 1:nE
    mbar(e) = p.rho*model.A(e);
    if etype(e) == 1, mbar(e) = mbar(e) + rhoC*pi/4*model.Di(e)^2; end
end
model.wself = -mbar*9.81/1000;               % kN/m (down)
if isfield(p,'selfWeight') && p.selfWeight
    wglob(:,2) = wglob(:,2) + model.wself;
end
wloc = zeros(nE,2);                          % [wx' wy'] local components
for e = 1:nE
    d = nodes(elems(e,2),:) - nodes(elems(e,1),:);  c = d(1)/norm(d);  s = d(2)/norm(d);
    wloc(e,:) = [c*wglob(e,1) + s*wglob(e,2), -s*wglob(e,1) + c*wglob(e,2)];
end

model.nodes   = nodes;     model.names  = names;
model.elems   = elems;     model.enames = enames;   model.etype = etype;
model.truss   = truss;
model.support = support;   model.loads  = loads;
model.wglob   = wglob;     model.wloc   = wloc;
model.mbar    = mbar/1000;                   % t/m  (kN s^2/m^2) for dynamics
jm = 0;  if isfield(p,'jointMass'), jm = p.jointMass; end
model.jointMass = jm*double(~any(support,2));    % kg at every free joint
model.content = 'Empty';  if isfield(p,'content'), model.content = p.content; end
model.selfWeight = isfield(p,'selfWeight') && p.selfWeight;
if strcmpi(p.supportMode,'Rigid')
    model.ks = Inf;   model.kth = Inf;
else
    model.ks = p.ks;  model.kth = p.kth;
end
model.E = p.E;  model.fy = p.fy;  model.rho = p.rho;  model.Kbuck = p.Kbuck;
model.mainSec = mainSec;  model.braceSec = braceSec;
model.braceType = p.braceType;
model.isCustom = isCustom;
if isCustom
    model.supTypes = {};
    Y = nodes(:,2);  freeN = find(~any(support,2));
    if isempty(freeN), freeN = (1:nN).'; end
    [~,k] = max(Y(freeN) - 1e-6*nodes(freeN,1));
    model.topNode = freeN(k);
    model.H = max(Y) - min(Y);
    if model.H <= 0, model.H = max(nodes(:,1)) - min(nodes(:,1)); end
    model.braceNames = enames(truss.');
else
    model.supTypes = p.supTypes;
    model.H = p.H;  model.topNode = 3;
    model.braceNames = enames(etype == 2);
end
model.driftLimit = p.driftLimit;
end

function [nodes,names,elems,enames,etype,truss,support,loads] = pf_sketch_topology(p)
H = p.H;  a = p.a;  b = p.b;  c = p.c;
nodes = [0 0; a 0; a H; a+b H; a+b 0; a+b+c 0];
names = {'A','B','C','D','E','F'};
elems  = [1 2; 2 3; 3 4; 4 5; 5 6];
enames = {'AB','BC','CD','DE','EF'};
etype  = ones(5,1);                 % 1 = main pipe, 2 = brace

% brace BD may end part-way along CD (brace-position study): split CD at G
bdTop = 4;
alpha = min(max(p.braceAlpha,0.05),1);
if p.braces(2) && alpha < 1 - 1e-9
    nodes(end+1,:) = nodes(3,:) + alpha*(nodes(4,:) - nodes(3,:));
    names{end+1} = 'G';
    g = size(nodes,1);
    elems(3,:) = [3 g];   enames{3} = 'CG';
    elems(end+1,:) = [g 4];  enames{end+1} = 'GD';  etype(end+1,1) = 1;
    bdTop = g;
end
if p.memberBE                       % bottom member B-E (continuous bottom line in the sketch)
    elems(end+1,:) = [2 5];  enames{end+1} = 'BE';  etype(end+1,1) = 1;
end
braceDef = { [1 3],'AC';  [2 bdTop],['B' names{bdTop}];  [3 5],'CE';  [4 6],'DF' };
for k = 1:4
    if p.braces(k)
        elems(end+1,:) = braceDef{k,1};          %#ok<AGROW>
        enames{end+1}  = braceDef{k,2};          %#ok<AGROW>
        if p.endDiagFrame && (k == 1 || k == 4)
            etype(end+1,1) = 1;          %#ok<AGROW> AC, DF as rigid pipe (frame) members
        else
            etype(end+1,1) = 2;          %#ok<AGROW> hinged brace (member type 3)
        end
    end
end
truss = (etype == 2) & strcmpi(p.braceType,'Pinned');
nN = size(nodes,1);
support = zeros(nN,3);              % [u v theta] 1 = restrained
for n = 1:6
    support(n,:) = supportCode(p.supTypes{n});
end
loads = zeros(nN,3);
for k = 1:size(p.loadTable,1)
    n = p.loadTable(k,1);
    if n >= 1 && n <= 6
        loads(n,:) = loads(n,:) + p.loadTable(k,2:4);
    end
end
end

function [nodes,names,elems,enames,etype,truss,support,loads] = pf_custom_topology(cs)
%PF_CUSTOM_TOPOLOGY  Structure from the editor tables (any size).
%   cs.nodes   {name, X, Y, support}
%   cs.members {name, node i, node j, 'Main pipe'|'Brace pipe', 'Rigid'|'Pinned'}
%   cs.jloads  {node, Fx, Fy, M}
N = cs.nodes;  M = cs.members;
if size(N,1) < 2 || size(M,1) < 1, error('Structure editor: define at least 2 nodes and 1 member.'); end
names = strtrim(N(:,1)).';
if numel(unique(names)) < numel(names), error('Structure editor: node names must be unique.'); end
nodes = cell2mat(N(:,2:3));
if any(~isfinite(nodes(:))), error('Structure editor: node coordinates must be numbers.'); end
nN = numel(names);  nE = size(M,1);
support = zeros(nN,3);
for n = 1:nN, support(n,:) = supportCode(N{n,4}); end
elems = zeros(nE,2);  enames = strtrim(M(:,1)).';  etype = ones(nE,1);  truss = false(nE,1);
if numel(unique(enames)) < nE, error('Structure editor: member names must be unique.'); end
for e = 1:nE
    i = find(strcmp(names,strtrim(M{e,2})),1);  j = find(strcmp(names,strtrim(M{e,3})),1);
    if isempty(i) || isempty(j), error('Member %s: unknown node "%s" or "%s".',M{e,1},M{e,2},M{e,3}); end
    if i == j, error('Member %s: both ends are the same node.',M{e,1}); end
    if norm(nodes(j,:)-nodes(i,:)) < 1e-9, error('Member %s has zero length.',M{e,1}); end
    elems(e,:) = [i j];
    if strncmpi(M{e,4},'Brace',5), etype(e) = 2; end
    truss(e) = strcmpi(M{e,5},'Pinned');
end
loads = zeros(nN,3);
J = cs.jloads;
for k = 1:size(J,1)
    n = find(strcmp(names,strtrim(J{k,1})),1);
    v = [J{k,2:4}];
    if all(v == 0), continue; end
    if isempty(n), error('Joint load row %d: unknown node "%s".',k,J{k,1}); end
    loads(n,:) = loads(n,:) + v;
end
end

function r = supportCode(type)
switch type
    case 'Pin',                   r = [1 1 0];
    case 'Roller (v restrained)', r = [0 1 0];
    case 'Roller (u restrained)', r = [1 0 0];
    case 'Fixed',                 r = [1 1 1];
    case 'Free',                  r = [0 0 0];
    otherwise, error('pf_build_model:support','Unknown support type "%s".',type);
end
end

function d = pf_load_dirs()
d = {'Global Y','Global X','Local (perpendicular)','Local (axial)'};
end

function [names,rho] = pf_contents()
%PF_CONTENTS  Pipe contents and their density (kg/m^3).
names = {'Empty','Natural gas (7 MPa)','Crude oil','Water'};
rho   = [0 60 850 1000];
end


%%
%% Direct stiffness solver
%%
function res = pf_solve(model)
%PF_SOLVE  Direct stiffness solution of the 2-D pipe frame (3 DOF per joint).
%   Steps: element k' and T -> k = T'k'T -> assemble K -> add support springs
%   -> fixed-end forces of member loads -> equivalent joint loads
%   -> partition free/restrained DOFs -> solve K_ff D_f = F_f - F_f^F
%   -> reactions -> member end forces q = k' T d + q_F
%   -> stress (with the span moment of loaded members), buckling, drift, mass.
nN = size(model.nodes,1);  nE = size(model.elems,1);  ndof = 3*nN;
K  = zeros(ndof);
el = repmat(struct('i',0,'j',0,'L',0,'c',0,'s',0,'k',[],'T',[],'kg',[],'dof',[],'FEF',zeros(6,1)),nE,1);
Feq = zeros(ndof,1);

for e = 1:nE
    i = model.elems(e,1);  j = model.elems(e,2);
    dx = model.nodes(j,1) - model.nodes(i,1);
    dy = model.nodes(j,2) - model.nodes(i,2);
    Le = hypot(dx,dy);  c = dx/Le;  s = dy/Le;
    [k,T] = pf_element(model.E,model.A(e),model.I(e),Le,c,s,model.truss(e));
    kg  = T.'*k*T;
    dof = [3*i-2 3*i-1 3*i 3*j-2 3*j-1 3*j];
    K(dof,dof) = K(dof,dof) + kg;
    FEF = pf_fef(model.wloc(e,1),model.wloc(e,2),Le,model.truss(e));
    Feq(dof) = Feq(dof) - T.'*FEF;          % equivalent joint loads = -T' Q_F
    el(e) = struct('i',i,'j',j,'L',Le,'c',c,'s',s,'k',k,'T',T,'kg',kg,'dof',dof,'FEF',FEF);
end

Fj     = reshape(model.loads.',[],1);
F      = Fj + Feq;
supDof = find(reshape(model.support.',[],1)).';
Ksp    = zeros(ndof);
if isinf(model.ks)
    fixed = supDof;                         % rigid supports: remove DOFs
else
    fixed = [];                             % flexible supports: springs on diagonal
    isRot = mod(supDof,3) == 0;
    Ksp(sub2ind([ndof ndof],supDof(~isRot),supDof(~isRot))) = model.ks;
    Ksp(sub2ind([ndof ndof],supDof(isRot),supDof(isRot)))   = model.kth;
end
Kt = K + Ksp;
% rotations of joints that only connect pinned members have no stiffness:
% they do not affect the solution, so they are held (removed) as well
inactive = find(all(abs(Kt) < 1e-12*max(abs(Kt(:))),2).' & mod(1:ndof,3) == 0);
fixed = union(fixed,inactive);
free = setdiff(1:ndof,fixed);
Kff  = Kt(free,free);
if isempty(free) || rcond(Kff) < 1e-14
    error('pf_solve:unstable', ...
        'Stiffness matrix is singular: the structure is unstable (mechanism). Check supports and member connections.');
end

U = zeros(ndof,1);
U(free) = Kff \ F(free);

Rall = K*U - F;                 % = -ks*u at spring DOFs, reaction at rigid DOFs
R = zeros(ndof,1);
R(supDof) = Rall(supDof);

% member end forces and checks
q = zeros(nE,6);
[N,V,Mi,Mj,Mmax,sig,util,Pcr,buck,mass] = deal(zeros(nE,1));
for e = 1:nE
    d  = U(el(e).dof);
    qe = el(e).k * (el(e).T * d) + el(e).FEF;
    q(e,:) = qe.';
    N(e)  = (qe(4) - qe(1))/2;  % axial force (mean), tension positive
    V(e)  = qe(2);
    Mi(e) = qe(3);  Mj(e) = qe(6);
    xs = linspace(0,el(e).L,41);
    Mx = -qe(3) + qe(2)*xs + model.wloc(e,2)*xs.^2/2;      % sagging +
    Mmax(e) = max(abs(Mx));
    Nmax = max(abs([qe(1) qe(4)]));
    sig(e)  = Nmax/model.A(e) + Mmax(e)/model.S(e);
    util(e) = sig(e)/model.fy;
    Pcr(e)  = pi^2*model.E*model.I(e)/(model.Kbuck*el(e).L)^2;   % Euler
    buck(e) = max(-N(e),0)/Pcr(e);
    mass(e) = model.rho*model.A(e)*el(e).L;
end

% equilibrium check (loads + reactions); equivalent loads are statically
% equivalent to the member loads, so they can be used for the check
Ft = reshape(F + R,3,[]).';
X  = model.nodes(:,1);  Y = model.nodes(:,2);
eq = [sum(Ft(:,1)), sum(Ft(:,2)), sum(X.*Ft(:,2) - Y.*Ft(:,1) + Ft(:,3))];

% performance
uTop = U(3*model.topNode-2);
Fxt  = sum(F(1:3:end));                  % total horizontal load (joint + member)
Klat = NaN;
if abs(sum(model.loads(:,1))) > 0 && abs(uTop) > 0
    Klat = sum(model.loads(:,1)) / uTop;
end

th  = char(952);
lab = cell(1,ndof);
for n = 1:nN
    lab(3*n-2:3*n) = {['u' model.names{n}], ['v' model.names{n}], [th model.names{n}]};
end

[maxUtil,iu] = max(util);
[maxBuck,ib] = max(buck);
res = struct('K',K,'Ksp',Ksp,'Kt',Kt,'Kff',Kff,'F',F,'Fj',Fj,'Feq',Feq,'U',U,'R',R, ...
    'free',free,'fixed',fixed,'supDof',supDof,'el',el,'q',q, ...
    'N',N,'V',V,'Mi',Mi,'Mj',Mj,'Mmax',Mmax,'sig',sig,'util',util,'Pcr',Pcr,'buck',buck, ...
    'mass',mass,'totalMass',sum(mass),'braceMass',sum(mass(model.etype==2)), ...
    'eq',eq,'uTop',uTop,'Klat',Klat,'Fxt',Fxt, ...
    'driftAllow',model.H/model.driftLimit, ...
    'driftOK',abs(uTop) <= model.H/model.driftLimit, ...
    'maxUtil',maxUtil,'maxUtilMember',model.enames{iu}, ...
    'maxBuck',maxBuck,'maxBuckMember',model.enames{ib}, ...
    'dofLabels',{lab},'wfac',1);
end

function FEF = pf_fef(wx,wy,L,isTruss)
%PF_FEF  Fixed-end forces Q_F (local) of a uniform load wx' (axial) and
%   wy' (perpendicular), acting on the member in the local DOF directions.
%   Rigid member (type 0): fixed-fixed beam  ->  shears wL/2, moments wL^2/12
%   Pinned brace (type 3): simply supported  ->  shears wL/2, no end moments
if isTruss
    FEF = [-wx*L/2; -wy*L/2; 0; -wx*L/2; -wy*L/2; 0];
else
    FEF = [-wx*L/2; -wy*L/2; -wy*L^2/12; -wx*L/2; -wy*L/2; wy*L^2/12];
end
end

function [Nx,Vx,Mx] = pf_internal(model,res,e,x,fac)
%PF_INTERNAL  Axial force, shear and bending moment along member e at the
%   local positions x (m from end i).  N tension +, M sagging +.
%   fac scales the member load (load factor / time function).
if nargin < 5, fac = res.wfac; end
q = res.q(e,:);  w = fac*model.wloc(e,:);
Nx = -q(1) - w(1)*x;
Vx =  q(2) + w(2)*x;
Mx = -q(3) + q(2)*x + w(2)*x.^2/2;
end


%% 
%% Step-by-step report
%% 
function txt = pf_report(model,res)
%PF_REPORT  Step-by-step text of the complete matrix stiffness calculation.
th  = char(952);
E   = model.E;
lab = res.dofLabels;
loc = {'u_i','v_i',[th '_i'],'u_j','v_j',[th '_j']};
L1  = repmat('=',1,96);  L2 = repmat('-',1,96);
o = '';

o = [o sprintf('%s\n PIPE FRAME WITH DIAGONAL BRACING - MATRIX STIFFNESS METHOD (2-D frame, 3 DOF per joint)\n%s\n',L1,L1)];
o = [o sprintf('Units: kN, m, rad.  Global X to the right, Y up, %s counter-clockwise positive.\n\n',th)];

%% 1. input
o = [o sprintf('1. INPUT DATA\n%s\n',L2)];
o = [o sprintf('E   = %.4g kN/m^2  (%.0f GPa)\n',E,E/1e6)];
o = [o sprintf('fy  = %.4g kN/m^2  (%.0f MPa)\n',model.fy,model.fy/1e3)];
o = [o sprintf('rho = %.0f kg/m^3\n',model.rho)];
o = [o sprintf('Effective length factor for buckling K = %.2f\n',model.Kbuck)];
if isinf(model.ks), st = 'rigid';
else, st = sprintf('flexible springs, k = %.4g kN/m (translation), k_th = %.4g kNm/rad (rotation)',model.ks,model.kth); end
o = [o sprintf('Brace connection: %s     Supports: %s\n',model.braceType,st)];
o = [o sprintf('Braces present  : %s\n\n',strjoin(model.braceNames,', '))];
o = [o sprintf('%-6s%10s%10s%8s%8s%8s   %s\n','Joint','X (m)','Y (m)','DOF u','DOF v',['DOF ' th],'Support')];
for n = 1:size(model.nodes,1)
    o = [o sprintf('%-6s%10.3f%10.3f%8d%8d%8d   %s\n',model.names{n},model.nodes(n,1),model.nodes(n,2), ...
        3*n-2,3*n-1,3*n,supName(model.support(n,:)))]; %#ok<AGROW>
end
o = [o sprintf('\nApplied joint loads:\n')];
for n = 1:size(model.nodes,1)
    if any(model.loads(n,:))
        o = [o sprintf('  Joint %s : Fx = %g kN, Fy = %g kN, M = %g kNm\n',model.names{n},model.loads(n,:))]; %#ok<AGROW>
    end
end

%% 2. sections
o = [o sprintf('\n2. PIPE SECTION PROPERTIES\n%s\n',L2)];
secs = {model.mainSec,['Main pipe (' strjoin(model.enames(model.etype==1),', ') ')']; model.braceSec,'Brace pipe (hinged diagonals)'};
for k = 1:2
    s = secs{k,1};
    o = [o sprintf('%s:  Do = %.1f mm, t = %.2f mm\n',secs{k,2},s.Do*1e3,s.t*1e3)]; %#ok<AGROW>
    o = [o sprintf('  Di = Do - 2t = %.4f - 2(%.5f) = %.5f m\n',s.Do,s.t,s.Di)]; %#ok<AGROW>
    o = [o sprintf('  A  = pi/4 (Do^2 - Di^2) = pi/4 (%.5f^2 - %.5f^2) = %.4e m^2  (%.0f mm^2)\n',s.Do,s.Di,s.A,s.A*1e6)]; %#ok<AGROW>
    o = [o sprintf('  I  = pi/64(Do^4 - Di^4) = pi/64(%.5f^4 - %.5f^4) = %.4e m^4  (%.4e mm^4)\n',s.Do,s.Di,s.I,s.I*1e12)]; %#ok<AGROW>
    o = [o sprintf('  S  = I/(Do/2) = %.4e m^3    r = sqrt(I/A) = %.4f m\n',s.S,s.r)]; %#ok<AGROW>
    o = [o sprintf('  EA = %.4e kN    EI = %.4e kN m^2    mass = rho*A = %.2f kg/m\n\n',E*s.A,E*s.I,model.rho*s.A)]; %#ok<AGROW>
end

%% 3. element matrices
o = [o sprintf('3. ELEMENT STIFFNESS MATRICES\n%s\n',L2)];
o = [o sprintf(['Local frame element stiffness k'' (DOFs u_i v_i %s_i u_j v_j %s_j):\n' ...
    '  [ EA/L      0         0     -EA/L      0         0    ]\n' ...
    '  [   0   12EI/L^3   6EI/L^2     0   -12EI/L^3   6EI/L^2 ]\n' ...
    '  [   0    6EI/L^2    4EI/L      0    -6EI/L^2    2EI/L  ]\n' ...
    '  [-EA/L      0         0      EA/L      0         0    ]\n' ...
    '  [   0  -12EI/L^3  -6EI/L^2     0    12EI/L^3  -6EI/L^2 ]\n' ...
    '  [   0    6EI/L^2    2EI/L      0    -6EI/L^2    4EI/L  ]\n' ...
    'Pin-ended brace: bending terms = 0 (axial-only truss element).\n' ...
    'Transformation T = [R 0; 0 R],  R = [c s 0; -s c 0; 0 0 1],  c = dx/L, s = dy/L\n' ...
    'Global element stiffness k = T^T k'' T\n\n'],th,th)];
for e = 1:numel(res.el)
    q = res.el(e);  Le = q.L;
    i = q.i;  j = q.j;
    dx = model.nodes(j,1)-model.nodes(i,1);  dy = model.nodes(j,2)-model.nodes(i,2);
    if model.etype(e) == 1, ty = 'main pipe, frame element';
    elseif model.truss(e), ty = 'brace, pin-ended truss element';
    else, ty = 'brace, rigid-jointed frame element'; end
    o = [o sprintf('Element %d: %s  (%s -> %s), %s\n',e,model.enames{e},model.names{i},model.names{j},ty)]; %#ok<AGROW>
    o = [o sprintf('  L = sqrt(%.3f^2 + %.3f^2) = %.4f m,   c = %.4f,   s = %.4f\n',dx,dy,Le,q.c,q.s)]; %#ok<AGROW>
    o = [o sprintf('  EA/L = %.4e kN/m',E*model.A(e)/Le)]; %#ok<AGROW>
    if model.truss(e)
        o = [o sprintf('   (bending terms = 0)\n')]; %#ok<AGROW>
    else
        EI = E*model.I(e);
        o = [o sprintf(',  12EI/L^3 = %.4e,  6EI/L^2 = %.4e,  4EI/L = %.4e,  2EI/L = %.4e\n', ...
            12*EI/Le^3,6*EI/Le^2,4*EI/Le,2*EI/Le)]; %#ok<AGROW>
    end
    o = [o sprintf('  Global DOF numbers: [%s]  = %s\n',num2str(q.dof),strjoin(lab(q.dof),' '))]; %#ok<AGROW>
    o = [o '  Local stiffness k'':' newline mat2txt(q.k,loc,loc)]; %#ok<AGROW>
    o = [o '  Transformation T:' newline mat2txt(q.T,loc,lab(q.dof))]; %#ok<AGROW>
    o = [o '  Global element stiffness k = T''k''T:' newline mat2txt(q.kg,lab(q.dof),lab(q.dof)) newline]; %#ok<AGROW>
end

%% 4. global K
o = [o sprintf('4. ASSEMBLED GLOBAL STIFFNESS MATRIX K (%d x %d)\n%s\n',numel(lab),numel(lab),L2)];
o = [o sprintf('Each element k is added into K at its global DOF numbers (code-number technique).\n')];
o = [o mat2txt(res.K,lab,lab)];
if ~isinf(model.ks)
    o = [o sprintf('\nSupport springs added to the diagonal at DOFs %s\n', strjoin(lab(res.supDof),', '))];
    o = [o sprintf('  k = %.4g kN/m on translations, k_th = %.4g kNm/rad on rotations\n',model.ks,model.kth)];
end

%% 5. boundary conditions
o = [o sprintf('\n5. BOUNDARY CONDITIONS AND LOAD VECTOR\n%s\n',L2)];
o = [o sprintf('Support DOFs    : %s\n',strjoin(lab(res.supDof),', '))];
if isinf(model.ks)
    o = [o sprintf('Restrained DOFs (D = 0, removed): %s\n',strjoin(lab(res.fixed),', '))];
else
    o = [o sprintf('No DOFs removed - support DOFs are elastic springs.\n')];
end
o = [o sprintf('Free DOFs (%d)   : %s\n',numel(res.free),strjoin(lab(res.free),', '))];
o = [o sprintf('Load vector F_f :\n')];
for d = res.free
    if res.F(d) ~= 0, o = [o sprintf('  F(%s) = %g\n',lab{d},res.F(d))]; end %#ok<AGROW>
end
o = [o sprintf('  (all other entries 0)\n')];

%% 5b. member loads
if any(model.wloc(:))
    o = [o sprintf('\n5b. DISTRIBUTED MEMBER LOADS: FIXED-END FORCES AND EQUIVALENT JOINT LOADS\n%s\n',L2)];
    o = [o sprintf(['Rigid member (fixed-fixed): Q_F = [-wx L/2, -wy L/2, -wy L^2/12, -wx L/2, -wy L/2, +wy L^2/12]\n' ...
        'Pinned brace (simply supported): Q_F = [-wx L/2, -wy L/2, 0, -wx L/2, -wy L/2, 0]\n' ...
        'Equivalent joint loads {F_E} = -[T]^T {Q_F};  solve K_ff D_f = F_f + F_E,f;  member forces q = k''T d + Q_F\n'])];
    if model.selfWeight, o = [o sprintf('Self-weight included (steel + %s).\n',model.content)]; end
    for e = 1:numel(res.el)
        if ~any(model.wloc(e,:)), continue; end
        q = res.el(e);
        o = [o sprintf('%s: w global = (%.4f, %.4f) kN/m,  w local = (%.4f, %.4f) kN/m,  L = %.4f m\n', ...
            model.enames{e},model.wglob(e,:),model.wloc(e,:),q.L)]; %#ok<AGROW>
        o = [o sprintf('   Q_F = [%s]\n   F_E = -T''Q_F = [%s]  at %s\n',sprintf(' %.4f',q.FEF), ...
            sprintf(' %.4f',-q.T.'*q.FEF),strjoin(lab(q.dof),' '))]; %#ok<AGROW>
    end
    o = [o sprintf('Total load vector (joint + equivalent) at the free DOFs:\n')];
    for d = res.free
        if abs(res.F(d)) > 1e-12, o = [o sprintf('  F(%s) = %.4f\n',lab{d},res.F(d))]; end %#ok<AGROW>
    end
end

%% 6. reduced system
o = [o sprintf('\n6. REDUCED SYSTEM  K_ff * D_f = F_f\n%s\n',L2)];
o = [o mat2txt(res.Kff,lab(res.free),lab(res.free))];

%% 7. displacements
o = [o sprintf('\n7. SOLUTION D_f = K_ff^-1 F_f : JOINT TRANSLATIONS AND SLOPES\n%s\n',L2)];
o = [o sprintf('%-6s%14s%14s%14s%12s\n','Joint','u (mm)','v (mm)',[th ' (rad)'],[th ' (deg)'])];
for n = 1:size(model.nodes,1)
    u = res.U(3*n-2:3*n);
    o = [o sprintf('%-6s%14.4f%14.4f%14.4e%12.5f\n',model.names{n},u(1)*1e3,u(2)*1e3,u(3),u(3)*180/pi)]; %#ok<AGROW>
end

%% 8. member forces
o = [o sprintf('\n8. MEMBER END FORCES  q = k'' T d   (N tension +)\n%s\n',L2)];
for e = 1:numel(res.el)
    q  = res.el(e);
    d  = res.U(q.dof);  dl = q.T*d;
    o = [o sprintf('%s:  d  = [%s]\n',model.enames{e},sprintf(' %.4e',d))]; %#ok<AGROW>
    o = [o sprintf('%s   d'' = T d = [%s]\n',blanks(numel(model.enames{e})),sprintf(' %.4e',dl))]; %#ok<AGROW>
    o = [o sprintf('%s   q  = k''d'' = [%s]  (kN, kNm)\n',blanks(numel(model.enames{e})),sprintf(' %.3f',res.q(e,:)))]; %#ok<AGROW>
    o = [o sprintf('     N = %.3f kN, V = %.3f kN, M_i = %.3f kNm, M_j = %.3f kNm\n', ...
        res.N(e),res.V(e),res.Mi(e),res.Mj(e))]; %#ok<AGROW>
    o = [o sprintf('     sigma = |N|/A + |M|max/S = %.2f/%.4e + %.3f/%.4e = %.1f kN/m^2 = %.2f MPa  -> util = %.3f\n', ...
        abs(res.N(e)),model.A(e),max(abs(res.Mi(e)),abs(res.Mj(e))),model.S(e),res.sig(e),res.sig(e)/1e3,res.util(e))]; %#ok<AGROW>
    if res.N(e) < 0
        o = [o sprintf('     compression: Pcr = pi^2 EI/(K L)^2 = pi^2 (%.4e)/(%.2f x %.4f)^2 = %.1f kN,  N/Pcr = %.3f\n', ...
            E*model.I(e),model.Kbuck,res.el(e).L,res.Pcr(e),res.buck(e))]; %#ok<AGROW>
    end
end

%% 9. reactions
o = [o sprintf('\n9. SUPPORT REACTIONS  R = K D - F\n%s\n',L2)];
for d = res.supDof
    o = [o sprintf('  R(%s) = %10.3f\n',lab{d},res.R(d))]; %#ok<AGROW>
end
o = [o sprintf('Equilibrium check: sum Fx = %.2e kN, sum Fy = %.2e kN, sum M about origin = %.2e kNm\n', ...
    res.eq(1),res.eq(2),res.eq(3))];

%% 10. summary
o = [o sprintf('\n10. PERFORMANCE SUMMARY\n%s\n',L2)];
o = [o sprintf('Lateral drift at C          u_C  = %.4f mm  (H/%.0f)\n',res.uTop*1e3,model.H/abs(res.uTop))];
o = [o sprintf('Allowable drift H/%g        = %.2f mm   -> %s\n',model.driftLimit,res.driftAllow*1e3,okStr(res.driftOK))];
o = [o sprintf('Lateral stiffness K = P/u    = %.1f kN/m = %.3f kN/mm\n',res.Klat,res.Klat/1e3)];
o = [o sprintf('Max stress utilisation       = %.3f (member %s)  -> %s\n',res.maxUtil,res.maxUtilMember,okStr(res.maxUtil <= 1))];
o = [o sprintf('Max buckling ratio N/Pcr     = %.3f (member %s)  -> %s\n',res.maxBuck,res.maxBuckMember,okStr(res.maxBuck <= 1))];
o = [o sprintf('Steel mass: total = %.1f kg, braces = %.1f kg\n',res.totalMass,res.braceMass)];
txt = o;
end

% ---------------------------------------------------------------------
function s = mat2txt(M,rl,cl)
w = 11;
s = sprintf('%10s',' ');
for j = 1:size(M,2), s = [s sprintf('%*s',w,cl{j})]; end %#ok<AGROW>
s = [s newline];
for i = 1:size(M,1)
    row = sprintf('%11.4g',M(i,:));
    s = [s sprintf('%10s',rl{i}) row newline]; %#ok<AGROW>
end
end

function s = supName(r)
if isequal(r,[1 1 1]),     s = 'fixed';
elseif isequal(r,[1 1 0]), s = 'pin (u, v restrained)';
elseif isequal(r,[0 1 0]), s = 'roller (v restrained)';
elseif isequal(r,[1 0 0]), s = 'roller (u restrained)';
else,                      s = '-';
end
end

function s = okStr(b)
if b, s = 'OK'; else, s = 'NOT OK'; end
end


%% ==================================================================
%% Plotting
%% ==================================================================
function pf_plot_frame(ax,model,res,scale,lf)
%PF_PLOT_FRAME  Undeformed and (magnified) deformed shape of the frame.
%   Frame elements are drawn with cubic Hermite shape functions so the
%   member curvature from the joint slopes is visible.
%   lf = load factor (0..): loads and displacements are scaled by lf
%   (linear analysis), used by the load-application animation.
if nargin < 5, lf = 1; end
cla(ax);  hold(ax,'on');
X = model.nodes(:,1);  Y = model.nodes(:,2);
span = max(max(X) - min(X), max(Y) - min(Y));  sz = 0.025*span;
hU = [];  hD = [];
wf = lf;  if ~isempty(res) && isfield(res,'wfac'), wf = lf*res.wfac; end

for e = 1:size(model.elems,1)
    i = model.elems(e,1);  j = model.elems(e,2);
    if model.etype(e) == 1, ls = '-'; lw = 3; else, ls = '--'; lw = 1.5; end
    hU = plot(ax,X([i j]),Y([i j]),'LineStyle',ls,'Color',[0.65 0.65 0.65],'LineWidth',lw);
end

if ~isempty(res)
    xi = linspace(0,1,31);
    for e = 1:size(model.elems,1)
        q = res.el(e);  d = lf*(q.T*res.U(q.dof));  Le = q.L;
        u = (1-xi)*d(1) + xi*d(4);
        if model.truss(e)
            v = (1-xi)*d(2) + xi*d(5);
        else
            v = (1-3*xi.^2+2*xi.^3)*d(2) + Le*(xi-2*xi.^2+xi.^3)*d(3) ...
              + (3*xi.^2-2*xi.^3)*d(5)  + Le*(-xi.^2+xi.^3)*d(6);
        end
        % deflection of the member between its joints due to its own load
        w  = wf*model.wloc(e,:);  xs = xi*Le;  EI = model.E*model.I(e);
        if any(w)
            u = u + w(1)*xs.*(Le-xs)/(2*model.E*model.A(e));
            if model.truss(e)
                v = v + w(2)*xs.*(Le^3 - 2*Le*xs.^2 + xs.^3)/(24*EI);   % simply supported
            else
                v = v + w(2)*xs.^2.*(Le-xs).^2/(24*EI);                 % fixed-fixed
            end
        end
        xl = xi*Le + scale*u;  yl = scale*v;
        xg = X(q.i) + q.c*xl - q.s*yl;
        yg = Y(q.i) + q.s*xl + q.c*yl;
        if model.etype(e) == 1
            hD = plot(ax,xg,yg,'-','Color',[0 0.35 0.75],'LineWidth',2.5);
        else
            plot(ax,xg,yg,'-','Color',[0.85 0.25 0.1],'LineWidth',1.6);
        end
    end
end

% supports
for n = 1:size(model.nodes,1)
    r = model.support(n,:);
    if ~any(r), continue; end
    if ~isinf(model.ks)                         % flexible supports: draw the springs
        pf_draw_springs(ax,model,res,scale,lf,n,sz,n == find(any(model.support,2),1));
        continue
    end
    if all(r)                                   % fixed: solid block
        fill(ax,X(n)+[-1.5 1.5 1.5 -1.5]*sz,Y(n)+[0 0 -1 -1]*sz,[0.35 0.35 0.35],'EdgeColor','k');
    elseif r(1) && ~r(2)                        % roller restraining u: triangle on its side
        fill(ax,X(n)+[0 -1.6 -1.6]*sz,Y(n)+[0 -1 1]*sz,[0.35 0.35 0.35],'EdgeColor','k');
        plot(ax,X(n)-[2.2 2.2]*sz,Y(n)+[-1.5 1.5]*sz,'k-','LineWidth',2);
    else
        fill(ax,X(n)+[0 -sz sz],Y(n)+[0 -1.6*sz -1.6*sz],[0.35 0.35 0.35],'EdgeColor','k');
    end
    if all(r) || (r(1) && ~r(2))
        % symbol already complete
    elseif r(1)
        plot(ax,X(n)+[-1.5 1.5]*sz,Y(n)-[1.6 1.6]*sz,'k-','LineWidth',2);
    else
        plot(ax,X(n)+[-1.5 1.5]*sz,Y(n)-[2.2 2.2]*sz,'k-','LineWidth',2);
    end
    if ~isinf(model.ks)
        text(ax,X(n)+1.2*sz,Y(n)-1.4*sz,'k_s','Color',[0.5 0 0.5],'FontSize',9);
    end
end

% distributed member loads: row of arrows along the member
if isfield(model,'wglob')
    for e = 1:size(model.elems,1)
        g = lf*model.wglob(e,:);
        if ~any(g), continue; end
        i = model.elems(e,1);  j = model.elems(e,2);
        gd = g/norm(g);  al = 3*sz;
        for t = linspace(0.08,0.92,7)
            P = [X(i) Y(i)] + t*[X(j)-X(i) Y(j)-Y(i)];
            quiver(ax,P(1)-gd(1)*al,P(2)-gd(2)*al,gd(1)*al,gd(2)*al,0,'Color',[0.8 0.35 0], ...
                'LineWidth',1.2,'MaxHeadSize',0.9,'HandleVisibility','off');
        end
        T0 = [X(i) Y(i)] + 0.08*[X(j)-X(i) Y(j)-Y(i)] - gd*al;   % line joining the arrow tails
        T1 = [X(i) Y(i)] + 0.92*[X(j)-X(i) Y(j)-Y(i)] - gd*al;
        plot(ax,[T0(1) T1(1)],[T0(2) T1(2)],'-','Color',[0.8 0.35 0],'LineWidth',1.2,'HandleVisibility','off');
        Pm = [X(i)+X(j) Y(i)+Y(j)]/2 - gd*al*1.3;
        text(ax,Pm(1),Pm(2),sprintf('w = %.3g kN/m',norm(g)),'Color',[0.75 0.3 0],'FontSize',10, ...
            'FontWeight','bold','HorizontalAlignment','center');
    end
end

% joint labels and loads
for n = 1:size(model.nodes,1)
    text(ax,X(n)-1.4*sz,Y(n)+1.1*sz,model.names{n},'FontWeight','bold','FontSize',12);
    F = lf*model.loads(n,:);
    if F(3) ~= 0
        tt = linspace(0.3,1.9*pi,30);  rr = 2.2*sz;
        plot(ax,X(n)+rr*cos(tt),Y(n)+rr*sin(tt),'Color',[0 0.6 0],'LineWidth',2);
        text(ax,X(n)+rr,Y(n)+rr,sprintf('%g kNm',abs(F(3))),'Color',[0 0.5 0],'FontWeight','bold');
    end
    if F(1) ~= 0
        sg = sign(F(1));
        quiver(ax,X(n)-sg*5*sz,Y(n),sg*4.6*sz,0,0,'Color',[0 0.6 0],'LineWidth',2.5,'MaxHeadSize',2);
        text(ax,X(n)-sg*6*sz,Y(n)+1.2*sz,sprintf('%g kN',abs(F(1))),'Color',[0 0.5 0],'FontWeight','bold');
    end
    if F(2) ~= 0
        sg = sign(F(2));
        quiver(ax,X(n),Y(n)-sg*5*sz,0,sg*4.6*sz,0,'Color',[0 0.6 0],'LineWidth',2.5,'MaxHeadSize',2);
        text(ax,X(n)+0.5*sz,Y(n)-sg*5.5*sz,sprintf('%g kN',abs(F(2))),'Color',[0 0.5 0],'FontWeight','bold');
    end
end

axis(ax,'equal');  grid(ax,'on');  box(ax,'on');
xlim(ax,[min(X)-0.12*span, max(X)+0.12*span]);
ylim(ax,[min(Y)-0.15*span, max(Y)+0.15*span]);
xlabel(ax,'X (m)');  ylabel(ax,'Y (m)');
if isempty(res)
    title(ax,'Frame geometry');
    legend(ax,hU,{'Undeformed'},'Location','northeast');
else
    title(ax,sprintf('Deformed shape (x%.0f), load factor %.2f:  u_{%s} = %.3f mm,  K_{lat} = %.1f kN/mm', ...
        scale,lf,model.names{model.topNode},lf*res.uTop*1e3,res.Klat/1e3));
    legend(ax,[hU hD],{'Undeformed','Deformed (pipe)'},'Location','northeast');
end
hold(ax,'off');
end


%% ==================================================================
%% Comparison and parametric studies
%% ==================================================================
function C = pf_compare(p)
%PF_COMPARE  Analyse the standard bracing configurations with parameters p.
%   Returns drift, lateral stiffness, mass, stiffness gain and efficiency
%   (stiffness gained per kg of brace steel).
cfg = { 'Bare frame',          [0 0 0 0]
        'Single brace BD',     [0 1 0 0]
        'X-brace BD+CE',       [0 1 1 0]
        'End diagonals AC+DF', [1 0 0 1]
        'All four diagonals',  [1 1 1 1] };
n = size(cfg,1);
C.name = cfg(:,1);
[C.uTop,C.Klat,C.braceMass,C.totalMass,C.maxUtil,C.maxBuck] = deal(zeros(n,1));
C.driftOK = false(n,1);
for k = 1:n
    q = p;  q.braces = logical(cfg{k,2});
    r = pf_solve(pf_build_model(q));
    C.uTop(k) = r.uTop;      C.Klat(k) = r.Klat;
    C.braceMass(k) = r.braceMass;  C.totalMass(k) = r.totalMass;
    C.maxUtil(k) = r.maxUtil;      C.maxBuck(k) = r.maxBuck;
    C.driftOK(k) = r.driftOK;
end
C.braceMass = C.totalMass - C.totalMass(1);         % steel added to the bare frame (kg)
C.gain = C.Klat ./ C.Klat(1);                       % stiffness ratio to bare frame
C.eff  = (C.Klat - C.Klat(1)) ./ C.braceMass;       % kN/m gained per kg of added steel
C.eff(1) = NaN;
C.driftAllow = p.H/p.driftLimit;
end

function S = pf_sweep(p,name)
%PF_SWEEP  Parametric study for ANY structure (sketch frame or Structure editor).
%   Varies one parameter and records, for every value: the largest joint
%   displacement, the drift at the top joint, the lateral stiffness (when there
%   is a horizontal joint load), the largest stress utilisation, the largest
%   N/Pcr and the first natural frequency. For the sketch frame the bare
%   (unbraced) frame is also analysed for comparison.
%   name: 'Main pipe wall thickness' | 'Main pipe outer diameter' |
%         'Brace outer diameter' | 'Support spring stiffness' |
%         'Elastic modulus E' | 'Load factor'
S.logx = false;  S.note = '';
switch name
    case 'Main pipe wall thickness'
        x = 3:1:15;                       S.xlabel = 'Main pipe wall thickness t (mm)';
        x = x(x < 0.5*p.mainDo*1e3);
    case 'Main pipe outer diameter'
        x = [88.9 114.3 141.3 168.3 219.1 273.1 323.9];
        x = x(x > 2*p.mainT*1e3 + 1);     S.xlabel = 'Main pipe outer diameter D_o (mm)';
    case 'Brace outer diameter'
        x = [48.3 60.3 73.0 88.9 101.6 114.3 141.3 168.3];
        x = x(x > 2*p.braceT*1e3 + 1);    S.xlabel = 'Brace outer diameter D_o (mm)';
    case 'Support spring stiffness'
        x = logspace(3,7,17);             S.xlabel = 'Support spring stiffness k_s (kN/m)';
        S.logx = true;
    case 'Elastic modulus E'
        x = 50:25:250;                    S.xlabel = 'Elastic modulus E (GPa)';
    case 'Load factor'
        x = 0.25:0.25:3;                  S.xlabel = 'Load factor (x all applied loads)';
    otherwise
        error('pf_sweep:name','Unknown sweep parameter "%s".',name);
end
S.isCustom = isfield(p,'structure') && strncmpi(p.structure,'Custom',6);
if S.isCustom, S.structName = 'Structure editor model'; else, S.structName = 'Braced pipe frame (sketch)'; end
m0 = pf_build_model(p);
if strcmp(name,'Brace outer diameter') && ~any(m0.etype == 2)
    S.note = 'Note: this structure has no "Brace pipe" members, so the brace diameter does not change the results.';
end
if strcmp(name,'Load factor') && isfield(p,'selfWeight') && p.selfWeight
    S.note = 'Note: the load factor scales the joint and member loads; the self-weight is not scaled.';
end
n = numel(x);
[S.uBr,S.KBr,S.uBare,S.KBare,S.util,S.buck,S.uMax,S.f1,S.braceMass] = deal(nan(1,n));
for i = 1:n
    q = setParam(p,name,x(i));
    m = pf_build_model(q);
    r = pf_solve(m);
    tr = [r.U(1:3:end) r.U(2:3:end)];
    S.uMax(i) = max(sqrt(sum(tr.^2,2)));
    S.uBr(i) = r.uTop;    S.KBr(i) = r.Klat;   S.util(i) = r.maxUtil;   S.buck(i) = r.maxBuck;
    S.braceMass(i) = r.braceMass;
    try
        md = pf_modal(m,r,1);  S.f1(i) = md.f(1);
    catch
        % frequency not available (e.g. no free mass); keep NaN
    end
    if ~S.isCustom
        q0 = q;  q0.braces = false(1,4);
        r0 = pf_solve(pf_build_model(q0));
        S.uBare(i) = r0.uTop; S.KBare(i) = r0.Klat;
    end
end
S.x = x;  S.name = name;
[~,S.iBest] = min(S.uMax);
end

function q = setParam(q,name,v)
switch name
    case 'Main pipe wall thickness',  q.mainT   = v/1e3;
    case 'Main pipe outer diameter',  q.mainDo  = v/1e3;
    case 'Brace outer diameter',      q.braceDo = v/1e3;
    case 'Support spring stiffness',  q.supportMode = 'Flexible (springs)';  q.ks = v;
    case 'Elastic modulus E',         q.E = v*1e6;
    case 'Load factor'
        if ~isempty(q.loadTable), q.loadTable(:,2:4) = q.loadTable(:,2:4)*v; end
        q.memLoadTable = scaleCol(q.memLoadTable,3,v);
        if isfield(q,'custom')
            q.custom.jloads = scaleCol(q.custom.jloads,2:4,v);
            q.custom.mloads = scaleCol(q.custom.mloads,3,v);
        end
end
end

function C = scaleCol(C,cols,v)
if ~iscell(C) || isempty(C), return; end
for c = cols
    for k = 1:size(C,1)
        if isnumeric(C{k,c}), C{k,c} = C{k,c}*v; end
    end
end
end


%% ==================================================================
%% Force diagrams (axial, shear, bending moment)
%% ==================================================================
function pf_draw_springs(ax,model,res,scale,lf,n,sz,label)
%PF_DRAW_SPRINGS  Spring support at node n: a horizontal spring k_x to a wall,
%   a vertical spring k_y to the ground and a coil for the rotational spring
%   k_theta. In the deformed shape the springs stretch to the moved node.
X = model.nodes(n,1);  Y = model.nodes(n,2);  r = model.support(n,:);
xn = X;  yn = Y;
if ~isempty(res)
    d = lf*res.U(3*n-2:3*n);  xn = X + scale*d(1);  yn = Y + scale*d(2);
end
col = [0.5 0 0.55];  L = 3.2*sz;
zig = @(p0,p1) pf_zigzag(ax,p0,p1,6,0.45*sz,col);
if r(2)                                         % vertical spring to the ground
    y0 = Y - L;
    zig([xn yn],[xn y0]);
    plot(ax,xn+[-1.1 1.1]*sz,[y0 y0],'k-','LineWidth',2,'HandleVisibility','off');
    for t = -1:0.55:0.9
        plot(ax,xn+[t t-0.45]*sz,y0-[0 0.5]*sz,'k-','LineWidth',1,'HandleVisibility','off');
    end
    if label, text(ax,xn+0.6*sz,y0+0.5*L,'k_y','Color',col,'FontSize',10,'FontWeight','bold'); end
end
if r(1)                                         % horizontal spring to a wall
    x0 = X - L;
    zig([x0 yn],[xn yn]);
    plot(ax,[x0 x0],yn+[-1.1 1.1]*sz,'k-','LineWidth',2,'HandleVisibility','off');
    for t = -1:0.55:0.9
        plot(ax,x0-[0 0.5]*sz,yn+[t t-0.45]*sz,'k-','LineWidth',1,'HandleVisibility','off');
    end
    if label, text(ax,x0+0.25*L,yn+1.0*sz,'k_x','Color',col,'FontSize',10,'FontWeight','bold'); end
end
if r(3)                                         % rotational spring: coil around the node
    t = linspace(0,3.2*pi,80);  rr = sz*(0.35 + 0.22*t/pi);
    plot(ax,xn + rr.*cos(t),yn + rr.*sin(t),'-','Color',col,'LineWidth',1.3,'HandleVisibility','off');
    if label, text(ax,xn+1.3*sz,yn+1.3*sz,'k_\theta','Color',col,'FontSize',10,'FontWeight','bold'); end
end
plot(ax,xn,yn,'o','MarkerSize',5,'MarkerFaceColor',col,'MarkerEdgeColor','k','HandleVisibility','off');
end

function pf_spring_schematic(ax)
%PF_SPRING_SCHEMATIC  How a spring support works (drawn on its own, not on the frame):
%   (a) fixed support, (b) support on three springs that push back.
cla(ax);  hold(ax,'on');  axis(ax,'equal');  axis(ax,'off');
pur = [0.5 0 0.55];  ink = [0.13 0.11 0.2];  gry = [0.6 0.58 0.66];  red = [0.7 0.2 0.17];  blu = [0.12 0.37 0.62];
% ---- (a) fixed support at x = 0
plot(ax,[0 0],[0 2],'-','Color',gry,'LineWidth',5);
fill(ax,[-0.6 0.6 0.6 -0.6],[0 0 -0.35 -0.35],[0.35 0.33 0.4],'EdgeColor','none');
plot(ax,0,0,'o','MarkerSize',8,'MarkerFaceColor',ink,'MarkerEdgeColor',ink);
text(ax,0,2.45,'(a) Fixed support','HorizontalAlignment','center','FontWeight','bold','FontSize',13,'Color',ink);
text(ax,0,-0.85,'u = v = \theta = 0','HorizontalAlignment','center','FontSize',13,'Color',ink);
text(ax,0,-1.35,'support DOFs removed','HorizontalAlignment','center','FontSize',11,'Color',gry);
% ---- (b) spring support at x = 4, node moved by u, v, theta (exaggerated)
x0 = 4;  u = 0.45;  v = -0.32;  th = 0.22;  nd = [x0+u v];
plot(ax,[x0 x0],[0 2],'--','Color',gry,'LineWidth',3);
plot(ax,[nd(1) x0+0.25],[nd(2) 2],'-','Color',blu,'LineWidth',5);
plot(ax,x0,0,'o','MarkerSize',8,'MarkerFaceColor','w','MarkerEdgeColor',gry);
xw = x0 - 1.75;  yg = -1.75;
pf_zigzag(ax,[xw v],nd - [0.12 0],6,0.11,pur);
plot(ax,[xw xw],v+[-0.42 0.42],'-','Color',ink,'LineWidth',2.5);
for t = linspace(-0.42,0.34,6), plot(ax,[xw xw-0.15],v+[t t-0.15],'-','Color',ink); end
pf_zigzag(ax,nd - [0 0.12],[nd(1) yg],6,0.11,pur);
plot(ax,nd(1)+[-0.45 0.45],[yg yg],'-','Color',ink,'LineWidth',2.5);
for t = linspace(-0.45,0.36,6), plot(ax,nd(1)+[t t-0.15],[yg yg-0.15],'-','Color',ink); end
t = linspace(0,3.3*pi,120);  r = 0.13 + 0.06*t/pi;
plot(ax,nd(1)+r.*cos(t+th),nd(2)+r.*sin(t+th),'-','Color',pur,'LineWidth',1.4);
plot(ax,nd(1),nd(2),'o','MarkerSize',8,'MarkerFaceColor',pur,'MarkerEdgeColor',ink);
text(ax,xw+0.7,v+0.3,'k_x','FontSize',14,'Color',pur,'FontWeight','bold');
text(ax,nd(1)+0.22,-1.15,'k_y','FontSize',14,'Color',pur,'FontWeight','bold');
text(ax,nd(1)+0.45,nd(2)+0.4,'k_\theta','FontSize',14,'Color',pur,'FontWeight','bold');
quiver(ax,x0,0.08,u-0.05,0,0,'Color',ink,'LineWidth',1.2,'MaxHeadSize',0.8);
text(ax,x0+u/2,0.28,'u','FontSize',12,'Color',ink,'HorizontalAlignment','center');
quiver(ax,nd(1)+2.05,nd(2),-1.1,0,0,'Color',red,'LineWidth',2,'MaxHeadSize',0.5);
text(ax,nd(1)+2.15,nd(2),'R_x = -k_x u','FontSize',13,'Color',red);
quiver(ax,nd(1)+0.95,nd(2)-0.75,0,0.85,0,'Color',red,'LineWidth',2,'MaxHeadSize',0.5);
text(ax,nd(1)+1.1,nd(2)-0.62,'R_y = -k_y v','FontSize',13,'Color',red);
text(ax,nd(1)+0.95,nd(2)+0.95,'M = -k_\theta \theta','FontSize',13,'Color',red);
text(ax,x0+0.6,2.45,'(b) Spring support','HorizontalAlignment','center','FontWeight','bold','FontSize',13,'Color',ink);
text(ax,x0+0.6,-2.4,'the support moves; each spring pushes back','HorizontalAlignment','center','FontSize',11,'Color',gry);
xlim(ax,[-1.4 8.4]);  ylim(ax,[-2.7 2.8]);
hold(ax,'off');
end

function pf_zigzag(ax,p0,p1,nz,amp,col)
%PF_ZIGZAG  Spring symbol (zigzag) from point p0 to point p1.
v = p1 - p0;  Lz = norm(v);
if Lz < eps, return; end
e = v/Lz;  nrm = [-e(2) e(1)];
s = [0 0.15 linspace(0.2,0.8,2*nz+1) 0.85 1];
w = [0 0 0 repmat([1 -1],1,nz) 0 0];
w = w(1:numel(s));
P = p0 + s(:)*v + (amp*w(:))*nrm;
plot(ax,P(:,1),P(:,2),'-','Color',col,'LineWidth',1.4,'HandleVisibility','off');
end

function pf_plot_diagram(ax,model,res,type,userScale)
%PF_PLOT_DIAGRAM  N, V or M diagram drawn perpendicular to each member.
%   Internal forces along each member from its end forces q (local axes)
%   and its distributed load (pf_internal): N tension +, M sagging +.
%   With a member load V is linear and M is a parabola.
cla(ax);  hold(ax,'on');
X = model.nodes(:,1);  Y = model.nodes(:,2);
span = max(max(X)-min(X),max(Y)-min(Y));
nE = size(model.elems,1);
nx = 31;
vals = zeros(nE,nx);
for e = 1:nE
    xs = linspace(0,res.el(e).L,nx);
    [Nx,Vx,Mx] = pf_internal(model,res,e,xs);
    switch type
        case 'Axial force N',    vals(e,:) = Nx;   unit = 'kN';
        case 'Shear force V',    vals(e,:) = Vx;   unit = 'kN';
        otherwise,               vals(e,:) = Mx;   unit = 'kNm';
    end
end
mx = max(abs(vals(:)));
if mx < 1e-9, mx = 1; end
if userScale > 0, fac = userScale; else, fac = 0.12*span/mx; end
for e = 1:nE
    i = model.elems(e,1);  j = model.elems(e,2);
    if model.etype(e) == 1, ls = '-'; else, ls = '--'; end
    plot(ax,X([i j]),Y([i j]),'k','LineStyle',ls,'LineWidth',1.4);
    v = vals(e,:);
    if max(abs(v)) < 1e-6*mx, continue; end
    nrm = [-res.el(e).s res.el(e).c];
    t   = linspace(0,1,nx).';
    P   = [X(i) Y(i)] + t*[X(j)-X(i) Y(j)-Y(i)];
    Q   = P + fac*v.'*nrm;
    if mean(v) >= 0, col = [0 0.45 0.74]; else, col = [0.85 0.2 0.1]; end
    fill(ax,[P(1,1); Q(:,1); P(end,1)],[P(1,2); Q(:,2); P(end,2)],col, ...
        'FaceAlpha',0.3,'EdgeColor',col,'LineWidth',1.2);
    if max(v)-min(v) < 1e-6*mx
        Qm = Q(round(nx/2),:);
        text(ax,Qm(1),Qm(2),sprintf('%.2f',v(1)),'Color',col,'FontSize',8,'FontWeight','bold');
    else
        text(ax,Q(1,1),Q(1,2),sprintf('%.2f',v(1)),'Color',col,'FontSize',8,'FontWeight','bold');
        text(ax,Q(end,1),Q(end,2),sprintf('%.2f',v(end)),'Color',col,'FontSize',8,'FontWeight','bold');
        [~,k] = max(abs(v));
        if k > 2 && k < nx-1 && abs(v(k)) > 1.05*max(abs(v([1 end])))     % interior peak
            text(ax,Q(k,1),Q(k,2),sprintf('%.2f',v(k)),'Color',col,'FontSize',8,'FontWeight','bold');
        end
    end
end
for n = 1:size(model.nodes,1)
    if any(model.support(n,:))
        plot(ax,X(n),Y(n),'ks','MarkerSize',10,'MarkerFaceColor',[0.5 0.5 0.5]);
    end
    text(ax,X(n)-0.035*span,Y(n)+0.03*span,model.names{n},'FontWeight','bold','FontSize',11);
end
axis(ax,'equal');  grid(ax,'on');  box(ax,'on');
xlim(ax,[min(X)-0.15*span, max(X)+0.15*span]);
ylim(ax,[min(Y)-0.2*span, max(Y)+0.2*span]);
xlabel(ax,'X (m)');  ylabel(ax,'Y (m)');
title(ax,sprintf('%s diagram (%s)   max |value| = %.2f %s',type,unit,mx,unit));
legend(ax,'off');
hold(ax,'off');
end


%% ==================================================================
%% 3-D frame analysis (6 DOF per joint)
%% ==================================================================
function m3 = pf3_build(p)
%PF3_BUILD  The 2-D frame repeated at Z = 0 (front) and Z = W (back),
%   optionally tied by transverse pipes and braced in plan / end planes.
m2 = pf_build_model(p);
n  = size(m2.nodes,1);
nodes  = [m2.nodes zeros(n,1); m2.nodes p.W3*ones(n,1)];
names  = [m2.names, strcat(m2.names,'''')];
elems  = [m2.elems; m2.elems + n];
enames = [m2.enames, strcat(m2.enames,'''')];
etype  = [m2.etype; m2.etype];
truss  = [m2.truss; m2.truss];
A = [m2.A; m2.A];  I = [m2.I; m2.I];  S = [m2.S; m2.S];

extra = cell(0,3);                       % {[i j], name, type}  type 3 = tie
if p.ties3
    extra(end+1,:) = {[3 3+n],'CC''',3};
    extra(end+1,:) = {[4 4+n],'DD''',3};
end
if p.planBrace3
    extra(end+1,:) = {[3 4+n],'CD''',2};
    extra(end+1,:) = {[4 3+n],'DC''',2};
end
if p.sideBrace3
    extra(end+1,:) = {[2 3+n],'BC''',2};
    extra(end+1,:) = {[5 4+n],'ED''',2};
end
for k = 1:size(extra,1)
    elems(end+1,:) = extra{k,1};  enames{end+1} = extra{k,2};  %#ok<AGROW>
    t = extra{k,3};  etype(end+1,1) = t;                        %#ok<AGROW>
    if t == 2, sec = m2.braceSec; tr = strcmpi(p.braceType,'Pinned');
    else,      sec = m2.mainSec;  tr = false; end
    A(end+1,1) = sec.A;  I(end+1,1) = sec.I;  S(end+1,1) = sec.S;  truss(end+1,1) = tr; %#ok<AGROW>
end

sup = zeros(2*n,6);                      % [ux uy uz thx thy thz]
for k = 1:n
    s = m2.support(k,:);
    if all(s),     r = ones(1,6);
    elseif any(s), r = [s(1) s(2) 1 1 1 s(3)];   % partial support: also held out of plane
    else,          r = zeros(1,6);
    end
    sup(k,:) = r;  sup(k+n,:) = r;
end

loads = zeros(2*n,6);
loads(1:n,[1 2 6]) = m2.loads;
if p.loadBoth3, loads(n+1:2*n,[1 2 6]) = m2.loads; end
loads(p.FzNode3,3) = loads(p.FzNode3,3) + p.Fz3;

m3 = struct('nodes',nodes,'names',{names},'elems',elems,'enames',{enames}, ...
    'etype',etype,'truss',truss,'A',A,'I',I,'S',S,'J',2*I, ...
    'E',p.E,'G',p.E/(2*(1+p.nu)),'fy',p.fy,'rho',p.rho,'Kbuck',p.Kbuck, ...
    'support',sup,'loads',loads,'ks',m2.ks,'kth',m2.kth, ...
    'nBase',n,'FzNode',p.FzNode3,'Fz',p.Fz3);
end

function k = pf3_element(E,G,A,Iy,Iz,J,L,isTruss)
%PF3_ELEMENT  12x12 local stiffness of a 3-D frame element.
%   DOFs: [u1 v1 w1 thx1 thy1 thz1 u2 v2 w2 thx2 thy2 thz2]
k = zeros(12);
k([1 7],[1 7]) = E*A/L*[1 -1; -1 1];
if isTruss, return; end
k([4 10],[4 10]) = G*J/L*[1 -1; -1 1];
kz = E*Iz/L^3*[ 12   6*L   -12   6*L
               6*L 4*L^2 -6*L 2*L^2
               -12  -6*L    12  -6*L
               6*L 2*L^2 -6*L 4*L^2 ];      % bending in x-y (v, thz)
ky = E*Iy/L^3*[ 12  -6*L   -12  -6*L
              -6*L 4*L^2  6*L 2*L^2
               -12   6*L    12   6*L
              -6*L 2*L^2  6*L 4*L^2 ];      % bending in x-z (w, thy)
k([2 6 8 12],[2 6 8 12]) = kz;
k([3 5 9 11],[3 5 9 11]) = ky;
end

function r = pf3_solve(m)
%PF3_SOLVE  Direct stiffness solution of the 3-D frame.
nN = size(m.nodes,1);  nE = size(m.elems,1);  nd = 6*nN;
K  = zeros(nd);
el = repmat(struct('i',0,'j',0,'L',0,'k',[],'T',[],'lam',[],'dof',[]),nE,1);
for e = 1:nE
    i = m.elems(e,1);  j = m.elems(e,2);
    d  = m.nodes(j,:) - m.nodes(i,:);  Le = norm(d);  ex = d/Le;
    if abs(ex(2)) > 0.999, ref = [1 0 0]; else, ref = [0 1 0]; end
    ez = cross(ex,ref);  ez = ez/norm(ez);  ey = cross(ez,ex);
    lam = [ex; ey; ez];
    k   = pf3_element(m.E,m.G,m.A(e),m.I(e),m.I(e),m.J(e),Le,m.truss(e));
    T   = blkdiag(lam,lam,lam,lam);
    dof = [6*i-5:6*i, 6*j-5:6*j];
    K(dof,dof) = K(dof,dof) + T.'*k*T;
    el(e) = struct('i',i,'j',j,'L',Le,'k',k,'T',T,'lam',lam,'dof',dof);
end
F      = reshape(m.loads.',[],1);
supDof = find(reshape(m.support.',[],1)).';
Ksp    = zeros(nd);
if isinf(m.ks)
    fixed = supDof;
else
    fixed = [];
    isRot = mod(supDof-1,6) >= 3;
    Ksp(sub2ind([nd nd],supDof(~isRot),supDof(~isRot))) = m.ks;
    Ksp(sub2ind([nd nd],supDof(isRot),supDof(isRot)))   = m.kth;
end
free = setdiff(1:nd,fixed);
Kff  = K(free,free) + Ksp(free,free);
if rcond(Kff) < 1e-15
    error('pf3_solve:unstable','3-D stiffness matrix is singular: the 3-D structure is unstable.');
end
U = zeros(nd,1);
U(free) = Kff \ F(free);
R = zeros(nd,1);
Rall = K*U - F;
R(supDof) = Rall(supDof);

[N,Mi,Mj,sig,util,Pcr,buck,mass] = deal(zeros(nE,1));
q = zeros(nE,12);
for e = 1:nE
    qe = el(e).k * (el(e).T * U(el(e).dof));
    q(e,:) = qe.';
    N(e)  = qe(7);
    Mi(e) = hypot(qe(5),qe(6));  Mj(e) = hypot(qe(11),qe(12));
    sig(e)  = abs(N(e))/m.A(e) + max(Mi(e),Mj(e))/m.S(e);
    util(e) = sig(e)/m.fy;
    Pcr(e)  = pi^2*m.E*m.I(e)/(m.Kbuck*el(e).L)^2;
    buck(e) = max(-N(e),0)/Pcr(e);
    mass(e) = m.rho*m.A(e)*el(e).L;
end
Ft = reshape(F + R,6,[]).';
trans = reshape(U,6,[]).';
mag = sqrt(sum(trans(:,1:3).^2,2));
[maxDisp,iD] = max(mag);
[maxUtil,iu] = max(util);
[maxBuck,ib] = max(buck);
r = struct('K',K,'Kff',Kff,'U',U,'R',R,'F',F,'el',el,'q',q,'N',N,'Mi',Mi,'Mj',Mj, ...
    'sig',sig,'util',util,'Pcr',Pcr,'buck',buck,'mass',mass,'totalMass',sum(mass), ...
    'eq',sum(Ft(:,1:3),1),'maxDisp',maxDisp,'maxDispNode',m.names{iD}, ...
    'maxUtil',maxUtil,'maxUtilMember',m.enames{iu}, ...
    'maxBuck',maxBuck,'maxBuckMember',m.enames{ib});
end

function pf3_plot(ax,m,r,scale,lf)
%PF3_PLOT  Undeformed and deformed 3-D frame.  Plot axes: X along the
%   frame, Z out of plane, Y (global vertical) drawn upwards.
cla(ax);  hold(ax,'on');
P = m.nodes;
span = max(P(:,1)) - min(P(:,1));
cols = {[0 0.35 0.75],[0.85 0.25 0.1],[0.1 0.6 0.2]};
hU = [];  hT = gobjects(1,3);
for e = 1:size(m.elems,1)
    i = m.elems(e,1);  j = m.elems(e,2);
    if m.etype(e) == 2, ls = '--'; else, ls = '-'; end
    hU = plot3(ax,P([i j],1),P([i j],3),P([i j],2),'LineStyle',ls,'Color',[0.7 0.7 0.7],'LineWidth',1.2);
end
xi = linspace(0,1,25);
N1 = 1-3*xi.^2+2*xi.^3;  N2 = xi-2*xi.^2+xi.^3;  N3 = 3*xi.^2-2*xi.^3;  N4 = -xi.^2+xi.^3;
for e = 1:size(m.elems,1)
    q = r.el(e);  d = lf*(q.T*r.U(q.dof));  Le = q.L;
    u = (1-xi)*d(1) + xi*d(7);
    if m.truss(e)
        v = (1-xi)*d(2) + xi*d(8);   w = (1-xi)*d(3) + xi*d(9);
    else
        v = N1*d(2) + Le*N2*d(6)  + N3*d(8) + Le*N4*d(12);
        w = N1*d(3) - Le*N2*d(5)  + N3*d(9) - Le*N4*d(11);
    end
    loc = [xi*Le + scale*u; scale*v; scale*w];
    g = P(q.i,:).' + q.lam.' * loc;
    t = m.etype(e);
    if t == 1, lw = 2.5; else, lw = 1.6; end
    hT(t) = plot3(ax,g(1,:),g(3,:),g(2,:),'-','Color',cols{t},'LineWidth',lw);
end
for n = 1:size(P,1)
    if any(m.support(n,:))
        plot3(ax,P(n,1),P(n,3),P(n,2),'ks','MarkerSize',9,'MarkerFaceColor',[0.45 0.45 0.45]);
    end
    text(ax,P(n,1),P(n,3),P(n,2)+0.04*span,m.names{n},'FontWeight','bold','FontSize',10);
    Fn = lf*m.loads(n,1:3);
    ln = 0.15*span;
    dirs = eye(3);
    for c = 1:3
        if Fn(c) == 0, continue; end
        dv = sign(Fn(c))*dirs(c,:)*ln;
        s0 = P(n,:) - dv;
        quiver3(ax,s0(1),s0(3),s0(2),dv(1),dv(3),dv(2),0,'Color',[0 0.6 0],'LineWidth',2.5,'MaxHeadSize',0.8);
        text(ax,s0(1),s0(3),s0(2),sprintf('%g kN',abs(Fn(c))),'Color',[0 0.5 0],'FontWeight','bold');
    end
end
view(ax,[-38 22]);  axis(ax,'equal');  grid(ax,'on');  box(ax,'on');
xlabel(ax,'X (m)');  ylabel(ax,'Z (m)  out of plane');  zlabel(ax,'Y (m)  up');
title(ax,sprintf('3-D deformed shape (x%.0f), load factor %.2f:  max |d| = %.3f mm at %s', ...
    scale,lf,lf*r.maxDisp*1e3,r.maxDispNode));
lh = hU;  lt = {'Undeformed'};
nm = {'Frame pipe','Brace','Tie'};
for t = 1:3
    if isgraphics(hT(t)), lh(end+1) = hT(t); lt{end+1} = nm{t}; end %#ok<AGROW>
end
legend(ax,lh,lt,'Location','northeast');
try
    ax.Interactions = [rotateInteraction zoomInteraction];
catch
end
hold(ax,'off');
end


%% ==================================================================
%% Dynamic analysis: mass matrix, modal analysis, Newmark time history
%% ==================================================================
function M = pf_mass(model,res)
%PF_MASS  Global consistent mass matrix (units t = kN s^2/m).
%   Frame member (type 0): consistent mass of the Hermite beam
%       axial      m L/6   [2 1; 1 2]
%       bending    m L/420 [156 22L 54 -13L; 22L 4L^2 13L -3L^2; ...]
%   Pinned brace (type 3): consistent bar mass m L/6 [2 1; 1 2] in both
%   directions (rotation invariant).  m = mass per length of steel + contents.
%   Lumped joint masses are added to the translations.
nN = size(model.nodes,1);  ndof = 3*nN;
M = zeros(ndof);
for e = 1:size(model.elems,1)
    q = res.el(e);  L = q.L;  m = model.mbar(e);
    if model.truss(e)
        a = m*L/6;
        ml = a*[2 0 0 1 0 0; 0 2 0 0 1 0; 0 0 0 0 0 0; 1 0 0 2 0 0; 0 1 0 0 2 0; 0 0 0 0 0 0];
    else
        ml = pf_mass_local(m,L);
    end
    M(q.dof,q.dof) = M(q.dof,q.dof) + q.T.'*ml*q.T;
end
for n = 1:nN
    mj = model.jointMass(n)/1000;
    M(3*n-2,3*n-2) = M(3*n-2,3*n-2) + mj;
    M(3*n-1,3*n-1) = M(3*n-1,3*n-1) + mj;
end
end

function ml = pf_mass_local(m,L)
a = m*L/6;  b = m*L/420;
ml = [2*a 0       0          a   0       0
      0   156*b   22*L*b     0   54*b    -13*L*b
      0   22*L*b  4*L^2*b    0   13*L*b  -3*L^2*b
      a   0       0          2*a 0       0
      0   54*b    13*L*b     0   156*b   -22*L*b
      0  -13*L*b -3*L^2*b    0  -22*L*b   4*L^2*b];
end

function md = pf_modal(model,res,nModes)
%PF_MODAL  Natural frequencies and mode shapes:  [K_ff] {phi} = w^2 [M_ff] {phi}
%   Modes are mass-normalised (phi' M phi = 1).  Effective modal mass
%   ratios in X and Y show which modes a horizontal / vertical load excites.
M   = pf_mass(model,res);
f   = res.free;
Kff = res.Kff;  Mff = M(f,f);
Kff = (Kff+Kff.')/2;  Mff = (Mff+Mff.')/2;
% Solved as M phi = (1/w^2) K phi: K_ff is well conditioned, while M_ff can be
% nearly singular (joints with little or no mass), which makes eig(K,M) inaccurate.
[V,D] = eig(Mff,Kff);
lam = real(diag(D));
w2 = inf(size(lam));  w2(lam > 0) = 1./lam(lam > 0);    % massless modes: w = Inf
[w2,ix] = sort(w2);  V = real(V(:,ix));
for k = 1:size(V,2)
    mk = V(:,k).'*Mff*V(:,k);
    if mk > 0, V(:,k) = V(:,k)/sqrt(mk); end
    [~,im] = max(abs(V(:,k)));  V(:,k) = V(:,k)*sign(V(im,k));    % tidy sign
end
nm = min(max(1,round(nModes)),numel(f));
omega = sqrt(max(w2,0));
ndof = size(M,1);
Phi = zeros(ndof,nm);  Phi(f,:) = V(:,1:nm);
rX = double(mod(f,3) == 1).';  rY = double(mod(f,3) == 2).';
LX = V.'*Mff*rX;  LY = V.'*Mff*rY;
mX = rX.'*Mff*rX; mY = rY.'*Mff*rY;
md = struct('omega',omega(1:nm),'f',omega(1:nm)/(2*pi),'T',2*pi./omega(1:nm),'Phi',Phi, ...
    'effX',LX(1:nm).^2/mX,'effY',LY(1:nm).^2/mY,'gammaX',LX(1:nm),'gammaY',LY(1:nm), ...
    'omegaAll',omega,'M',M,'Mff',Mff,'Kff',Kff,'free',f,'massX',mX,'massY',mY);
end

function names = pf_time_functions()
names = {'Half-sine pulse (vehicle impact)','Rectangular pulse','Triangular pulse (blast)', ...
    'Step (suddenly applied)','Ramp to constant','Harmonic sin(2 pi f t)'};
end

function f = pf_timefun(name,t,td,freq)
%PF_TIMEFUN  Dimensionless load history f(t), peak value 1.
switch name
    case 'Half-sine pulse (vehicle impact)', f = sin(pi*t/td).*(t <= td);
    case 'Rectangular pulse',                f = double(t <= td);
    case 'Triangular pulse (blast)',         f = (1 - t/td).*(t <= td);
    case 'Step (suddenly applied)',          f = ones(size(t));
    case 'Ramp to constant',                 f = min(t/td,1);
    case 'Harmonic sin(2 pi f t)',           f = sin(2*pi*freq*t);
    otherwise, error('Unknown time function "%s".',name);
end
end

function ag = pf_ground_motion(t,seed)
%PF_GROUND_MOTION  Synthetic earthquake acceleration shape, peak |ag| = 1.
%   Sum of 80 sines (0.3 - 15 Hz) with random phases, amplitudes from a
%   Kanai-Tajimi spectrum (firm soil: f_g = 2.5 Hz, zeta_g = 0.6), times a
%   build-up / strong-motion / decay envelope.  Seeded -> reproducible.
s  = RandStream('mt19937ar','Seed',seed);
fk = linspace(0.3,15,80);  ph = 2*pi*rand(s,1,80);
fg = 2.5;  zg = 0.6;  r = fk/fg;
Sk = (1 + 4*zg^2*r.^2)./((1 - r.^2).^2 + 4*zg^2*r.^2);
x  = zeros(size(t));
for k = 1:numel(fk), x = x + sqrt(Sk(k))*sin(2*pi*fk(k)*t + ph(k)); end
Td = max(t(end),1e-6);  t1 = 0.12*Td;  t2 = 0.45*Td;
env = (t/t1).^2.*(t < t1) + (t >= t1 & t <= t2) + exp(-4*(t - t2)/(Td - t2)).*(t > t2);
ag = env.*x;  ag = ag/max(abs(ag)+eps);
end

function out = pf_newmark(Mff,Cff,Kff,Fp,ft,dt)
%PF_NEWMARK  Newmark average-acceleration method (gamma = 1/2, beta = 1/4),
%   unconditionally stable.  M u'' + C u' + K u = Fp f(t), starts at rest.
g = 0.5;  b = 0.25;
n = size(Kff,1);  nt = numel(ft);
U = zeros(n,nt);  Vv = zeros(n,nt);  A = zeros(n,nt);
A(:,1) = Mff \ (Fp*ft(1));
Kh = Kff + g/(b*dt)*Cff + 1/(b*dt^2)*Mff;
[R,flag] = chol((Kh+Kh.')/2);
c1 = 1/(b*dt^2);  c2 = 1/(b*dt);  c3 = 1/(2*b) - 1;
c4 = g/(b*dt);    c5 = g/b - 1;   c6 = dt*(g/(2*b) - 1);
for i = 1:nt-1
    u = U(:,i);  v = Vv(:,i);  a = A(:,i);
    rhs = Fp*ft(i+1) + Mff*(c1*u + c2*v + c3*a) + Cff*(c4*u + c5*v + c6*a);
    if flag == 0, u1 = R \ (R.' \ rhs); else, u1 = Kh \ rhs; end
    a1 = c1*(u1 - u) - c2*v - c3*a;
    v1 = v + dt*((1-g)*a + g*a1);
    U(:,i+1) = u1;  Vv(:,i+1) = v1;  A(:,i+1) = a1;
end
out = struct('U',U,'V',Vv,'A',A);
end

function dr = pf_dynamic(model,res,o)
%PF_DYNAMIC  Time-history analysis of the frame.
%   Load sources
%     'Joint force x f(t)'        F = P0 f(t) at one joint in X or Y
%     'Static load case x f(t)'   all static loads (joint + member) x f(t)
%     'Ground acceleration X'     F = -[M]{r} a_g(t),  a_g = PGA g x shape
%   Rayleigh damping  [C] = a0[M] + a1[K]  with zeta at modes 1 and 2.
md  = pf_modal(model,res,2);
f   = res.free;  ndof = numel(res.U);
Mff = md.Mff;  Kff = md.Kff;
w   = md.omegaAll(md.omegaAll > 1e-9 & isfinite(md.omegaAll));
z   = o.zeta;
if numel(w) >= 2
    a0 = 2*z*w(1)*w(2)/(w(1)+w(2));  a1 = 2*z/(w(1)+w(2));
else
    a0 = 2*z*w(1);  a1 = 0;
end
Cff = a0*Mff + a1*Kff;

% time step: resolve the first modes, the pulse and the forcing frequency
T1 = 2*pi/w(1);
Tk = 2*pi/w(min(6,numel(w)));
isEQ = strncmpi(o.source,'Ground',6);
dt = o.dt;
if dt <= 0
    c = [T1/40, Tk/20];
    if ~isEQ && any(strcmp(o.func,{'Half-sine pulse (vehicle impact)','Rectangular pulse', ...
            'Triangular pulse (blast)','Ramp to constant'})), c(end+1) = o.td/40; end
    if ~isEQ && strcmp(o.func,'Harmonic sin(2 pi f t)'), c(end+1) = 1/(40*o.freq); end
    if isEQ, c(end+1) = 0.005; end
    dt = max(min(c), o.Tend/20000);
end
t  = 0:dt:o.Tend;  nt = numel(t);

Fp = zeros(ndof,1);  wfac = zeros(1,nt);
switch o.source
    case 'Joint force x f(t)'
        dof = 3*o.node - 2 + strcmp(o.dir,'Y');
        Fp(dof) = o.P0;
        ft = pf_timefun(o.func,t,o.td,o.freq);
        srcTxt = sprintf('P0 = %g kN at %s in %s, %s',o.P0,model.names{o.node},o.dir,o.func);
    case 'Static load case x f(t)'
        Fp = res.F;
        ft = pf_timefun(o.func,t,o.td,o.freq);
        wfac = ft;
        srcTxt = sprintf('static load case x f(t), %s',o.func);
    otherwise
        rX = double(mod(1:ndof,3) == 1).';
        Fp = -md.M*rX*o.PGA*9.81;
        ft = pf_ground_motion(t,7);
        srcTxt = sprintf('synthetic earthquake, PGA = %.2f g, X direction',o.PGA);
end
if any(strcmp(o.func,{'Rectangular pulse','Step (suddenly applied)'})) && ~isEQ
    ft(1) = 1;   % load present from t = 0
end
nm = pf_newmark(Mff,Cff,Kff,Fp(f),ft,dt);
U = zeros(ndof,nt);  U(f,:) = nm.U;

monDof = 3*o.monNode - 2 + strcmp(o.monDir,'Y');
um = U(monDof,:);
[pk,ip] = max(abs(um));
ust = zeros(ndof,1);  ust(f) = Kff \ Fp(f);
ustm = ust(monDof)*max(abs(ft));
DAF = pk/max(abs(ustm),eps);

% support reactions and base shear
sd = res.supDof;
if isinf(model.ks)
    Rt = res.K(sd,:)*U - Fp(sd)*ft;
else
    Rt = -res.Ksp(sd,sd)*U(sd,:);
end
Vb = sum(Rt(mod(sd,3) == 1,:),1);
Vy = sum(Rt(mod(sd,3) == 2,:),1);

% member force envelopes
nE = size(model.elems,1);
[peakN,peakM,peakUtil,tUtil] = deal(zeros(nE,1));
for e = 1:nE
    q = res.el(e);
    Q = q.k*(q.T*U(q.dof,:)) + q.FEF*wfac;
    L = q.L;
    Mmid = -Q(3,:) + Q(2,:)*L/2 + model.wloc(e,2)*wfac*L^2/8;
    Ma = max(abs([Q(3,:); Q(6,:); Mmid]),[],1);
    Na = max(abs([Q(1,:); Q(4,:)]),[],1);
    ut = (Na/model.A(e) + Ma/model.S(e))/model.fy;
    [peakUtil(e),k] = max(ut);  tUtil(e) = t(k);
    peakN(e) = max(Na);  peakM(e) = max(Ma);
end
mxd = 0;  r2 = res;
for k = unique(round(linspace(1,nt,60)))
    r2.U = U(:,k);  mxd = max(mxd,pf_max_defl(model,r2,wfac(k)));
end
dr = struct('t',t,'dt',dt,'ft',ft,'U',U,'um',um,'peak',pk,'tpeak',t(ip),'ust',ustm,'DAF',DAF, ...
    'Vb',Vb,'Vy',Vy,'peakN',peakN,'peakM',peakM,'peakUtil',peakUtil,'tUtil',tUtil, ...
    'a0',a0,'a1',a1,'zeta',z,'T1',T1,'f1',1/T1,'wfac',wfac,'Fp',Fp,'src',srcTxt,'isEQ',isEQ, ...
    'monDof',monDof,'monLabel',res.dofLabels{monDof},'maxTrans',mxd,'PGA',o.PGA);
end


%% ==================================================================
%% Validation suite
%% ==================================================================
function T = pf_validation_suite()
%PF_VALIDATION_SUITE  Checks the matrix code against exact solutions.
%   Returns a cell table {group, case, quantity, reference, tool, error %, pass}.
p  = pf_default_params();
sec = pf_section(p.mainDo,p.mainT);
EI = p.E*sec.I;
T = cell(0,7);
    function add(grp,cs,qty,ref,val,tol)
        if nargin < 6, tol = 0.5; end
        err = 100*(val - ref)/max(abs(ref),eps);
        T(end+1,:) = {grp,cs,qty,ref,val,err,abs(err) <= tol};
    end
    function [m,r] = beam(L,nel,supL,supR,jl,ml,vertical)
        % straight member split into nel elements; supports at the two ends
        if nargin < 7, vertical = false; end
        q = p;  q.structure = 'Custom';
        cs.nodes = cell(nel+1,4);
        for k = 0:nel
            if vertical, xy = [0 k*L/nel]; else, xy = [k*L/nel 0]; end
            cs.nodes(k+1,:) = {sprintf('n%d',k),xy(1),xy(2),'Free'};
        end
        cs.nodes{1,4} = supL;  cs.nodes{end,4} = supR;
        cs.members = cell(nel,5);
        for k = 1:nel
            cs.members(k,:) = {sprintf('e%d',k),sprintf('n%d',k-1),sprintf('n%d',k),'Main pipe','Rigid'};
        end
        cs.jloads = jl;  cs.mloads = ml;
        if isempty(cs.mloads), cs.mloads = {'e1','Global Y',0}; end
        if isempty(cs.jloads), cs.jloads = {'n0',0,0,0}; end
        q.custom = cs;  q.memLoadTable = {'e1','Global Y',0};
        m = pf_build_model(q);  r = pf_solve(m);
    end
    function ml = udl(nel,w)
        ml = cell(nel,3);
        for k = 1:nel, ml(k,:) = {sprintf('e%d',k),'Global Y',w}; end
    end

L = 4;  P = 10;  w = -5;
% 1 cantilever tip load
[~,r] = beam(L,4,'Fixed','Free',{'n4',0,-P,0},{});
add('Static - point load','Cantilever, tip load P','tip deflection  P L^3/3EI (mm)',-P*L^3/(3*EI)*1e3,r.U(14)*1e3);
add('Static - point load','Cantilever, tip load P','tip slope  P L^2/2EI (rad)',-P*L^2/(2*EI),r.U(15));
% 2 propped cantilever, midspan load
[~,r] = beam(L,2,'Fixed','Roller (v restrained)',{'n1',0,-P,0},{});
add('Static - point load','Propped cantilever, P at midspan','prop reaction  5P/16 (kN)',5*P/16,r.R(8));
add('Static - point load','Propped cantilever, P at midspan','fixed-end moment  3PL/16 (kNm)',3*P*L/16,r.R(3));
% 3 cantilever UDL
[m,r] = beam(L,1,'Fixed','Free',{},udl(1,w));
add('Static - distributed load','Cantilever, UDL w','tip deflection  wL^4/8EI (mm)',w*L^4/(8*EI)*1e3,r.U(5)*1e3);
add('Static - distributed load','Cantilever, UDL w','base moment  wL^2/2 (kNm)',-w*L^2/2,r.R(3));
add('Static - distributed load','Cantilever, UDL w','base shear  wL (kN)',-w*L,r.R(2));
% 4 fixed-fixed UDL
[m,r] = beam(L,2,'Fixed','Fixed',{},udl(2,w));
add('Static - distributed load','Fixed-fixed beam, UDL w','end moment  wL^2/12 (kNm)',-w*L^2/12,r.R(3));
add('Static - distributed load','Fixed-fixed beam, UDL w','midspan deflection  wL^4/384EI (mm)',w*L^4/(384*EI)*1e3,r.U(5)*1e3);
[~,~,Mx] = pf_internal(m,r,1,L/2);
add('Static - distributed load','Fixed-fixed beam, UDL w','midspan moment  wL^2/24 (kNm)',-w*L^2/24,Mx);
% 5 simply supported UDL (one element: tests the span moment from Q_F)
[m,r] = beam(L,1,'Pin','Roller (v restrained)',{},udl(1,w));
add('Static - distributed load','Simply supported, UDL w (1 element)','max moment  wL^2/8 (kNm)',-w*L^2/8,r.Mmax(1));
add('Static - distributed load','Simply supported, UDL w (1 element)','end slope  wL^3/24EI (rad)',w*L^3/(24*EI),r.U(3));
[~,r] = beam(L,2,'Pin','Roller (v restrained)',{},udl(2,w));
add('Static - distributed load','Simply supported, UDL w (2 elements)','midspan deflection  5wL^4/384EI (mm)',5*w*L^4/(384*EI)*1e3,r.U(5)*1e3);

% 6 the hand calculation of the project frame (PDF, Steps 4-6)
m = pf_build_model(p);  r = pf_solve(m);
eN = @(nm) r.N(strcmp(m.enames,nm));
add('Hand calculation (PDF)','Braced pipe frame, P = 100 kN at C','Delta1 = u_C (mm)',0.7524,r.U(7)*1e3,0.1);
add('Hand calculation (PDF)','Braced pipe frame, P = 100 kN at C','Delta3 = theta_C (rad)',-1.4451e-4,r.U(9),0.1);
add('Hand calculation (PDF)','Braced pipe frame, P = 100 kN at C','Delta4 = u_D (mm)',0.4433,r.U(10)*1e3,0.1);
add('Hand calculation (PDF)','Braced pipe frame, P = 100 kN at C','N brace BD (kN)',16.438,eN('BD'),0.1);
add('Hand calculation (PDF)','Braced pipe frame, P = 100 kN at C','N brace CE (kN)',-27.908,eN('CE'),0.1);
add('Hand calculation (PDF)','Braced pipe frame, P = 100 kN at C','Rx at A (kN)',-39.480,r.R(1),0.1);

% 7 gravity load equilibrium (self-weight + water in the pipes)
q = p;  q.selfWeight = true;  q.content = 'Water';  q.loadTable = [3 0 0 0];
m = pf_build_model(q);  r = pf_solve(m);
Wtot = 0;
for e = 1:numel(r.el), Wtot = Wtot - m.wself(e)*r.el(e).L; end
add('Static - distributed load','Project frame, self-weight + water','sum of vertical reactions = total weight (kN)',Wtot,sum(r.R(2:3:end)),1e-6);

% 8 natural frequencies (Euler-Bernoulli beam theory)
mb = (p.rho*sec.A)/1000;                         % t/m
[m,r] = beam(L,10,'Fixed','Free',{},{});
md = pf_modal(m,r,8);
fb = md.f(pf_is_bending(md,m,'Y'));
c = sqrt(EI/(mb*L^4))/(2*pi);
add('Dynamic - modal','Cantilever, 10 elements','f1 = 1.8751^2/(2 pi) sqrt(EI/mL^4) (Hz)',1.87510407^2*c,fb(1),0.5);
add('Dynamic - modal','Cantilever, 10 elements','f2 = 4.6941^2/(2 pi) sqrt(EI/mL^4) (Hz)',4.69409113^2*c,fb(2),0.5);
[m,r] = beam(L,10,'Pin','Roller (v restrained)',{},{});
md = pf_modal(m,r,8);
fb = md.f(pf_is_bending(md,m,'Y'));
add('Dynamic - modal','Simply supported beam, 10 elements','f1 = (pi/2L^2) sqrt(EI/m) (Hz)',pi/(2*L^2)*sqrt(EI/mb),fb(1),0.5);
add('Dynamic - modal','Simply supported beam, 10 elements','f2 = 4 f1 (Hz)',4*pi/(2*L^2)*sqrt(EI/mb),fb(2),0.5);
% 8b lumped mass on a massless column: f = (1/2pi) sqrt(3EI/(M L^3))
[m,r] = beam(L,4,'Fixed','Free',{},{},true);
m.mbar(:) = 1e-9;  m.jointMass(:) = 0;  m.jointMass(end) = 2000;
md = pf_modal(m,r,3);
add('Dynamic - modal','Column with tip mass 2000 kg (massless)','f = sqrt(3EI/ML^3)/(2 pi) (Hz)',sqrt(3*EI/(2*L^3))/(2*pi),md.f(1),0.5);

% 9 Newmark integration against the exact SDOF solutions
wn = 2*pi;  k = wn^2;  dt = 0.001;  tt = 0:dt:3;
o = pf_newmark(1,0,k,k,ones(size(tt)),dt);              % step load, u_st = 1
add('Dynamic - time history','SDOF, step load (exact 1 - cos wt)','DAF = u_max/u_st',2,max(o.U),0.2);
add('Dynamic - time history','SDOF, step load (exact 1 - cos wt)','u at t = T/4',1-cos(wn*0.25),o.U(251),0.5);
for tdT = [0.25 1.0]
    td = tdT*1;  ft = pf_timefun('Half-sine pulse (vehicle impact)',tt,td,0);
    o = pf_newmark(1,0,k,k,ft,dt);
    ue = pf_halfsine_exact(tt,wn,td);
    add('Dynamic - time history',sprintf('SDOF, half-sine pulse t_d/T = %.2f',tdT), ...
        'peak u/u_st (exact solution)',max(abs(ue)),max(abs(o.U)),0.5);
end
z = 0.05;  Om = 0.8*wn;  tt = 0:dt:30;                  % damped steady state
o = pf_newmark(1,2*z*wn,k,k,sin(Om*tt),dt);
bt = Om/wn;  Rd = 1/sqrt((1-bt^2)^2 + (2*z*bt)^2);
add('Dynamic - time history','SDOF, harmonic load, zeta = 5 %, Om/w = 0.8', ...
    'steady-state amplitude Rd = 1/sqrt((1-b^2)^2+(2 z b)^2)',Rd,max(abs(o.U(tt > 20))),0.5);
end

function ok = pf_is_bending(md,m,dirn)
% true for modes whose motion is mainly transverse (dirn) rather than axial
ok = false(size(md.f));
for k = 1:numel(md.f)
    ph = md.Phi(:,k);
    a = norm(ph(1:3:end));  b = norm(ph(2:3:end));
    if strcmp(dirn,'Y'), ok(k) = b > a; else, ok(k) = a > b; end
end
end

function u = pf_halfsine_exact(t,wn,td)
% exact undamped response to p0 sin(pi t/td), p0/k = 1 (Chopra, Sec. 4.8)
Om = pi/td;  b = Om/wn;
u = zeros(size(t));
in = t <= td;
if abs(b-1) < 1e-9
    u(in) = 0.5*(sin(wn*t(in)) - wn*t(in).*cos(wn*t(in)));
    u1 = 0.5*(sin(wn*td) - wn*td*cos(wn*td));  v1 = 0.5*wn^2*td*sin(wn*td);
else
    u(in) = (sin(Om*t(in)) - b*sin(wn*t(in)))/(1-b^2);
    u1 = (sin(Om*td) - b*sin(wn*td))/(1-b^2);
    v1 = (Om*cos(Om*td) - b*wn*cos(wn*td))/(1-b^2);
end
tf = t(~in) - td;
u(~in) = u1*cos(wn*tf) + v1/wn*sin(wn*tf);
end

function pf_print_validation(T)
fprintf('\n%-26s %-44s %-52s %13s %13s %9s  %s\n','Group','Case','Quantity','Reference','This tool','Error %','Pass');
fprintf('%s\n',repmat('-',1,170));
for k = 1:size(T,1)
    fprintf('%-26s %-44s %-52s %13.6g %13.6g %9.4f  %s\n',T{k,1},T{k,2},T{k,3},T{k,4},T{k,5},T{k,6},yesNo(T{k,7}));
end
fprintf('%d of %d checks pass.\n',sum([T{:,7}]),size(T,1));
end


%% ==================================================================
%% Export to OpenSees (.py) and compare with OpenSees
%% ==================================================================
function pf_export_opensees(model,res,file,nModes,csvName,o,dr,cfg)
%PF_EXPORT_OPENSEES  Python (OpenSeesPy) script of the current model:
%   static analysis of the load case + modal analysis with consistent mass,
%   and (when the dynamic settings O and the app's result DR are given) the
%   same time-history analysis: same load f(t), dt, Rayleigh a0/a1 and
%   Newmark average acceleration.
%   Run:  pip install openseespy   then   python <file>
%   It writes <csvName> (static + modal) and <..._history.csv> (time history)
%   that the Validation tab compares with the app.
%   CFG (optional, from the OpenSees tab) - see pf_opensees_defaults.
if nargin < 7, o = [];  dr = []; end
if nargin < 8 || isempty(cfg), cfg = pf_opensees_defaults(); end
fid = fopen(file,'w');
if fid < 0, error('Cannot write %s',file); end
cl = onCleanup(@() fclose(fid));
pr = @(varargin) fprintf(fid,varargin{:});
nN = size(model.nodes,1);  nE = size(model.elems,1);
pr('"""Pipe frame exported from PipeFrameAdvanced: independent check in OpenSees.\n');
pr('Units kN, m, s, t.  Run:  pip install openseespy ;  python %s\n"""\n',strrep(file,'\','/'));
pr('import csv, math, os\nimport openseespy.opensees as ops\n\n');
pr('names = {%s}\n',strjoin(arrayfun(@(n) sprintf('%d: "%s"',n,model.names{n}),1:nN,'UniformOutput',false),', '));
pr('enames = {%s}\n',strjoin(arrayfun(@(e) sprintf('%d: "%s"',e,model.enames{e}),1:nE,'UniformOutput',false),', '));
pr('ops.wipe()\nops.model("basic", "-ndm", 2, "-ndf", 3)\n');
for n = 1:nN, pr('ops.node(%d, %.10g, %.10g)\n',n,model.nodes(n,1),model.nodes(n,2)); end
inact = setdiff(res.fixed,res.supDof);
if isinf(model.ks)
    for n = 1:nN
        s = model.support(n,:);  s(3) = s(3) || any(inact == 3*n);
        if any(s), pr('ops.fix(%d, %d, %d, %d)\n',n,s); end
    end
else
    pr('ops.uniaxialMaterial("Elastic", 11, %.10g)\nops.uniaxialMaterial("Elastic", 12, %.10g)\n',model.ks,model.kth);
    for n = 1:nN
        if any(inact == 3*n), pr('ops.fix(%d, 0, 0, 1)\n',n); end
        s = model.support(n,:);
        if ~any(s), continue; end
        pr('ops.node(%d, %.10g, %.10g)\nops.fix(%d, 1, 1, 1)\n',2000+n,model.nodes(n,1),model.nodes(n,2),2000+n);
        dirs = find(s);  mats = 11 + (dirs == 3);
        pr('ops.element("zeroLength", %d, %d, %d, "-mat", %s, "-dir", %s, "-doRayleigh", %d)\n',5000+n,2000+n,n, ...
            strjoin(arrayfun(@num2str,mats,'UniformOutput',false),', '),strjoin(arrayfun(@num2str,dirs,'UniformOutput',false),', '), ...
            cfg.doRayleigh);
    end
end
pr('# OpenSees settings: transf %s, mass %s, Rayleigh in truss/springs %d, system %s, numberer %s, eigen %s, Newmark %g/%g\n', ...
    cfg.transf,cfg.mass,cfg.doRayleigh,cfg.system,cfg.numberer,cfg.eigen,cfg.gamma,cfg.beta);
pr('ops.geomTransf("%s", 1)\nops.uniaxialMaterial("Elastic", 1, %.10g)\n',cfg.transf,model.E);
cm = strncmpi(cfg.mass,'Consistent',10);
for e = 1:nE
    i = model.elems(e,1);  j = model.elems(e,2);
    if model.truss(e)
        pr('ops.element("Truss", %d, %d, %d, %.10g, 1, "-rho", %.10g, "-cMass", %d, "-doRayleigh", %d)\n', ...
            e,i,j,model.A(e),model.mbar(e),cm,cfg.doRayleigh);
    else
        cms = '';  if cm, cms = ', "-cMass"'; end
        pr('ops.element("elasticBeamColumn", %d, %d, %d, %.10g, %.10g, %.10g, 1, "-mass", %.10g%s)\n', ...
            e,i,j,model.A(e),model.E,model.I(e),model.mbar(e),cms);
    end
end
for n = 1:nN
    if model.jointMass(n) > 0, pr('ops.mass(%d, %.10g, %.10g, 0.0)\n',n,model.jointMass(n)/1000,model.jointMass(n)/1000); end
end
pr('ops.timeSeries("Linear", 1)\nops.pattern("Plain", 1, 1)\n');
for n = 1:nN
    if any(model.loads(n,:)), pr('ops.load(%d, %.10g, %.10g, %.10g)\n',n,model.loads(n,:)); end
end
for e = 1:nE
    wl = model.wloc(e,:);
    if ~any(wl), continue; end
    if model.truss(e)                     % truss: simply supported, joint loads wL/2
        q = res.el(e);  fg = -q.T.'*q.FEF;
        pr('ops.load(%d, %.10g, %.10g, 0.0)\nops.load(%d, %.10g, %.10g, 0.0)\n', ...
            model.elems(e,1),fg(1),fg(2),model.elems(e,2),fg(4),fg(5));
    else
        pr('ops.eleLoad("-ele", %d, "-type", "-beamUniform", %.10g, %.10g)\n',e,wl(2),wl(1));
    end
end
pr('\nrows = []\n');
if cfg.doStatic
pr(['ops.system("%s")\nops.numberer("%s")\nops.constraints("Plain")\n' ...
    'ops.integrator("LoadControl", 1.0)\nops.algorithm("Linear")\nops.analysis("Static")\n' ...
    'assert ops.analyze(1) == 0\nops.reactions()\n'],cfg.system,cfg.numberer);
pr('for n, nm in names.items():\n    d = ops.nodeDisp(n)\n');
pr('    rows += [("disp", nm, "u", d[0]), ("disp", nm, "v", d[1]), ("disp", nm, "theta", d[2])]\n');
pr('    r = ops.nodeReaction(n)\n');
if ~isinf(model.ks)
    pr('    if (2000 + n) in ops.getNodeTags():\n        r = ops.nodeReaction(2000 + n)\n');
end
pr('    rows += [("reac", nm, "Rx", r[0]), ("reac", nm, "Ry", r[1]), ("reac", nm, "M", r[2])]\n');
pr('trusses = {%s}\n',strjoin(arrayfun(@num2str,find(model.truss).','UniformOutput',false),', '));
pr('for e, nm in enames.items():\n');
pr('    if e in trusses:\n        rows.append(("force", nm, "N", ops.eleResponse(e, "axialForce")[0]))\n        continue\n');
pr('    f = ops.eleResponse(e, "localForce")\n');
pr('    rows += [("force", nm, k, v) for k, v in zip(["Q1", "Q2", "Q3", "Q4", "Q5", "Q6"], f)]\n');
pr('    rows.append(("force", nm, "N", f[3]))\n');
pr('ops.wipeAnalysis()\n');
end
if cfg.doModal
    nmx = numel(res.free)-1;
    if strcmp(cfg.eigen,'-genBandArpack'), nmx = numel(res.free)-2; end
    pr('nmodes = min(%d, %d)\n',nModes,nmx);
    pr('lam = ops.eigen("%s", nmodes)\n',cfg.eigen);
    pr('for k, l in enumerate(lam, 1):\n    rows.append(("freq", str(k), "Hz", math.sqrt(l) / (2 * math.pi)))\n');
end
pr('out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "%s")\n',csvName);
pr('with open(out, "w", newline="") as fh:\n    csv.writer(fh).writerows([("kind", "id", "comp", "value")] + rows)\n');
pr('print("OpenSees results written to", out)\n');
if isempty(dr) || ~cfg.doHist, return; end
% ---------------- time history (same as the app's Newmark analysis)
hName = strrep(csvName,'_results.csv','_history.csv');
if strcmp(hName,csvName), hName = [csvName(1:end-4) '_history.csv']; end
pr('\n# ---- time history: %s\n',strrep(dr.src,'"',''''));
pr('ops.wipeAnalysis()\nops.remove("loadPattern", 1)\nops.reset()\nops.setTime(0.0)\n');
pr('dt = %.12g\nnsteps = %d\n',dr.dt,numel(dr.t)-1);
isEQ = strncmpi(o.source,'Ground',6);
vals = dr.ft(:).';  if isEQ, vals = vals*o.PGA*9.81; end
pr('fvals = [');
for a = 1:8:numel(vals)
    pr('%s',strjoin(arrayfun(@(v) sprintf('%.12g',v),vals(a:min(a+7,end)),'UniformOutput',false),', '));
    if a+8 <= numel(vals), pr(',\n    '); end
end
pr(']\nops.timeSeries("Path", 2, "-dt", dt, "-values", *fvals)\n');
if isEQ
    pr('ops.pattern("UniformExcitation", 2, 1, "-accel", 2)\n');
elseif strcmp(o.source,'Joint force x f(t)')
    ld = [0 0 0];  ld(1 + strcmp(o.dir,'Y')) = o.P0;
    pr('ops.pattern("Plain", 2, 2)\nops.load(%d, %.10g, %.10g, 0.0)\n',o.node,ld(1),ld(2));
else
    pr('ops.pattern("Plain", 2, 2)\n');
    for n = 1:nN
        if any(model.loads(n,:)), pr('ops.load(%d, %.10g, %.10g, %.10g)\n',n,model.loads(n,:)); end
    end
    for e = 1:nE
        wl = model.wloc(e,:);
        if ~any(wl), continue; end
        if model.truss(e)
            q = res.el(e);  fg = -q.T.'*q.FEF;
            pr('ops.load(%d, %.10g, %.10g, 0.0)\nops.load(%d, %.10g, %.10g, 0.0)\n', ...
                model.elems(e,1),fg(1),fg(2),model.elems(e,2),fg(4),fg(5));
        else
            pr('ops.eleLoad("-ele", %d, "-type", "-beamUniform", %.10g, %.10g)\n',e,wl(2),wl(1));
        end
    end
end
pr('ops.rayleigh(%.12g, %.12g, 0.0, 0.0)\n',dr.a0,dr.a1);
pr(['ops.system("%s")\nops.numberer("%s")\nops.constraints("Plain")\n' ...
    'ops.integrator("Newmark", %.10g, %.10g)\nops.algorithm("Linear")\nops.analysis("Transient")\n'], ...
    cfg.system,cfg.numberer,cfg.gamma,cfg.beta);
pr('hist = [[0.0] + [0.0] * (3 * len(names))]\n');
pr('for i in range(nsteps):\n    assert ops.analyze(1, dt) == 0\n');
pr('    row = [ops.getTime()]\n    for n in names:\n        row += ops.nodeDisp(n)[:3]\n    hist.append(row)\n');
pr('hdr = ["t"] + [f"{names[n]}_{c}" for n in names for c in ("u", "v", "theta")]\n');
pr('outh = os.path.join(os.path.dirname(os.path.abspath(__file__)), "%s")\n',hName);
pr('with open(outh, "w", newline="") as fh:\n    csv.writer(fh).writerows([hdr] + hist)\n');
pr('print("OpenSees time history written to", outh)\n');
end

function py = pf_find_python()
%PF_FIND_PYTHON  Python executable: MATLAB's pyenv, else the first python on PATH.
py = '';
try
    pe = pyenv;
    if strlength(pe.Executable) > 0, py = char(pe.Executable); end
catch
end
if isempty(py) && ispc
    [st,out] = system('where python');
    if st == 0
        L = strtrim(splitlines(strtrim(out)));
        L = L(~contains(L,'WindowsApps'));
        if ~isempty(L), py = L{1}; end
    end
    if isempty(py)
        [st,out] = system('py -c "import sys; print(sys.executable)"');
        if st == 0, py = strtrim(out); end
    end
elseif isempty(py)
    [st,out] = system('which python3');
    if st == 0, py = strtrim(out); end
end
if isempty(py), py = 'python'; end
end

function cfg = pf_opensees_defaults()
%PF_OPENSEES_DEFAULTS  OpenSees model settings that reproduce the app exactly.
cfg = struct('python','', ...            % Python executable ('' = auto)
    'folder','', ...                     % where the script and CSVs go
    'base','PipeFrame', ...              % file name: <base>_opensees.py
    'doStatic',true,'doModal',true,'doHist',true, ...
    'transf','Linear', ...               % Linear | PDelta | Corotational
    'mass','Consistent (-cMass)', ...    % Consistent (-cMass) | Lumped
    'doRayleigh',1, ...                  % Rayleigh damping also in Truss / zeroLength
    'system','FullGeneral', ...          % FullGeneral | BandGeneral | UmfPack
    'numberer','Plain', ...              % Plain | RCM
    'eigen','-fullGenLapack', ...        % -fullGenLapack | -genBandArpack
    'gamma',0.5,'beta',0.25, ...         % Newmark (average acceleration)
    'tol',0.5);                          % pass tolerance (%)
end

function C = pf_compare_opensees_dyn(model,dr,file)
%PF_COMPARE_OPENSEES_DYN  App Newmark time history vs OpenSees (history CSV).
%   For every joint DOF: peak |value| over time, and the largest difference
%   anywhere in the history relative to the overall peak of that kind.
H = readmatrix(file);
C = cell(0,7);
nN = size(model.nodes,1);
if size(H,1) ~= numel(dr.t) || abs(H(2,1)-dr.t(2)) > 1e-9*max(dr.t(2),1)
    error(['The OpenSees history (%d steps) does not match the current dynamic settings (%d steps).\n' ...
        'Export the OpenSees script again and re-run it.'],size(H,1),numel(dr.t));
end
Ua = dr.U(1:3*nN,:).';          % nt x 3nN (app)
Uo = H(:,2:end);                 % nt x 3nN (OpenSees)
cmp = {'u','v','theta'};
for d = 1:3
    cols = d:3:3*nN;
    sc = max(max(abs(Uo(:,cols))));  if sc == 0, continue; end
    for n = 1:nN
        c = 3*(n-1) + d;
        pa = max(abs(Ua(:,c)));  po = max(abs(Uo(:,c)));
        if po < 1e-12*sc && pa < 1e-12*sc, continue; end
        err = 100*max(abs(Ua(:,c)-Uo(:,c)))/sc;
        C(end+1,:) = {'OpenSees - time history',model.names{n},['peak |' cmp{d} '(t)|'],po,pa,err,err < 0.5}; %#ok<AGROW>
    end
end
[pk,ip] = max(abs(Uo(:,dr.monDof)));
C(end+1,:) = {'OpenSees - time history',dr.monLabel,'time of peak (s)',H(ip,1),dr.tpeak, ...
    100*(dr.tpeak-H(ip,1))/max(H(ip,1),eps),abs(dr.tpeak-H(ip,1)) < 1.5*dr.dt};
dafO = pk/max(abs(dr.ust),eps);
C(end+1,:) = {'OpenSees - time history',dr.monLabel,'DAF',dafO,dr.DAF, ...
    100*(dr.DAF-dafO)/dafO,abs(dr.DAF-dafO) < 0.005*dafO};
end

function C = pf_compare_opensees(model,res,md,file)
%PF_COMPARE_OPENSEES  App results vs the CSV written by the OpenSees script.
%   Error is relative to the largest value of the same kind (so that small
%   values near zero do not give meaningless percentages).
raw = readcell(file,'Delimiter',',');
raw = raw(2:end,:);
C = cell(0,7);
kinds = {'disp','reac','force','freq'};
for kk = 1:numel(kinds)
    rows = raw(strcmp(raw(:,1),kinds{kk}),:);
    if isempty(rows), continue; end
    app = nan(size(rows,1),1);  ops = cell2mat(rows(:,4));
    for r = 1:size(rows,1)
        id = rows{r,2};  if isnumeric(id), id = num2str(id); end
        cp = rows{r,3};
        switch kinds{kk}
            case 'disp'
                n = find(strcmp(model.names,id),1);  d = find(strcmp({'u','v','theta'},cp));
                app(r) = res.U(3*n-3+d);
            case 'reac'
                n = find(strcmp(model.names,id),1);  d = find(strcmp({'Rx','Ry','M'},cp));
                if ~model.support(n,d), app(r) = NaN; continue; end
                if isinf(model.ks), app(r) = res.R(3*n-3+d);
                else, app(r) = -res.Ksp(3*n-3+d,3*n-3+d)*res.U(3*n-3+d); end
            case 'force'
                e = find(strcmp(model.enames,id),1);
                if strcmp(cp,'N') && model.truss(e), app(r) = res.N(e);   % bar: mean axial force
                elseif strcmp(cp,'N'), app(r) = res.q(e,4);
                else, app(r) = res.q(e,str2double(cp(2))); end
            case 'freq'
                k = str2double(id);
                if ~isempty(md) && k <= numel(md.f), app(r) = md.f(k); end
        end
    end
    ok = ~isnan(app);
    sc = max(abs(ops(ok)));  if sc == 0, sc = 1; end
    for r = find(ok).'
        id = rows{r,2};  if isnumeric(id), id = num2str(id); end
        if strcmp(kinds{kk},'freq'), err = 100*(app(r)-ops(r))/ops(r);
        else, err = 100*(app(r)-ops(r))/sc; end
        C(end+1,:) = {['OpenSees - ' kinds{kk}],id,rows{r,3},ops(r),app(r),err,abs(err) < 0.5}; %#ok<AGROW>
    end
end
end

function pf_selftest()
%PF_SELFTEST  Validation suite + example OpenSees scripts and,
%   when the OpenSees result files exist, the comparison with OpenSees.
folder = fullfile(fileparts(mfilename('fullpath')),'exports');
if ~exist(folder,'dir'), mkdir(folder); end
T = pf_validation_suite();
pf_print_validation(T);
p = pf_default_params();
cases = struct('name',{},'p',{});
cases(end+1) = struct('name','sketch_frame_P100','p',p);
q = p;  q.memLoadTable = {'CD','Global Y',-10};  q.selfWeight = true;  q.content = 'Water';
cases(end+1) = struct('name','sketch_frame_P100_UDL_water','p',q);
q = p;  q.supportMode = 'Flexible (springs)';
cases(end+1) = struct('name','sketch_frame_springs','p',q);
q = p;  q.structure = 'Custom (Structure editor tab)';  q.selfWeight = true;  q.content = 'Crude oil';
cases(end+1) = struct('name','pipe_rack_3bay_2tier','p',q);
q = p;  q.structure = 'Custom (Structure editor tab)';
q.custom = pf_template('Pipe bridge truss (Pratt)',struct('nb',6,'nt',1,'B',3,'Ht',3,'brace','None','wp',-6,'Fl',0));
cases(end+1) = struct('name','pipe_bridge_truss','p',q);
for c = cases
    m = pf_build_model(c.p);  r = pf_solve(m);  md = pf_modal(m,r,6);
    o = c.p.dyn;  o.node = m.topNode;  o.monNode = m.topNode;  o.monDir = 'X';
    dr = pf_dynamic(m,r,o);  o.dtUsed = dr.dt;
    pf_export_opensees(m,r,fullfile(folder,[c.name '_opensees.py']),6,[c.name '_opensees_results.csv'],o,dr);
    fprintf('\n%s: %d nodes, %d members, %d DOF (%d free). f1..f3 = %s Hz\n',c.name,size(m.nodes,1), ...
        size(m.elems,1),numel(r.U),numel(r.free),sprintf('%.3f ',md.f(1:min(3,end))));
    fprintf('   impact: peak %s = %.4f mm at t = %.4f s, DAF = %.3f, dt = %.2e s\n',dr.monLabel,dr.peak*1e3,dr.tpeak,dr.DAF,dr.dt);
    csv = fullfile(folder,[c.name '_opensees_results.csv']);
    if exist(csv,'file')
        C = pf_compare_opensees(m,r,md,csv);
        hcsv = fullfile(folder,[c.name '_opensees_history.csv']);
        if exist(hcsv,'file'), C = [C; pf_compare_opensees_dyn(m,dr,hcsv)]; end %#ok<AGROW>
        e = abs(cell2mat(C(:,6)));
        fprintf('   OpenSees comparison: %d values, max |error| = %.2e %% (relative to largest value of each kind)\n', ...
            size(C,1),max(e));
        for kk = {'OpenSees - disp','OpenSees - reac','OpenSees - force','OpenSees - freq','OpenSees - time history'}
            s = strcmp(C(:,1),kk{1});
            if any(s), fprintf('      %-18s n = %3d   max |err| = %.2e %%\n',kk{1},sum(s),max(e(s))); end
        end
        writecell([{'Group','Id','Quantity','OpenSees','PipeFrameAdvanced','Error %','Pass'}; C], ...
            fullfile(folder,[c.name '_comparison.csv']));
    else
        fprintf('   (run %s_opensees.py to create the OpenSees results)\n',c.name);
    end
end
writecell([{'Group','Case','Quantity','Reference','PipeFrameAdvanced','Error %','Pass'}; T],fullfile(folder,'validation_suite.csv'));
fprintf('\nFiles written to %s\n',folder);
end

function pf_handdata(file)
%PF_HANDDATA  Numbers used by the advanced handwritten solution (JSON).
p = pf_default_params();
S = struct();
% A: P = 100 kN at C + w = -10 kN/m on CD
q = p;  q.memLoadTable = {'CD','Global Y',-10};
m = pf_build_model(q);  r = pf_solve(m);
S.A = struct('U',r.U,'R',r.R,'q',r.q,'N',r.N,'Mmax',r.Mmax,'F',r.F,'enames',{m.enames}, ...
    'Kff',r.Kff,'free',r.free,'eq',r.eq,'util',r.util);
q2 = p;  q2.memLoadTable = {'CD','Global Y',-10};  q2.loadTable = [3 0 0 0];
r2 = pf_solve(pf_build_model(q2));  S.Aw = struct('U',r2.U);
r0 = pf_solve(pf_build_model(p));   S.A0 = struct('U',r0.U,'q',r0.q);
% B: self-weight + water
q = p;  q.selfWeight = true;  q.content = 'Water';
m = pf_build_model(q);  r = pf_solve(m);
S.B = struct('wglob',m.wglob,'wloc',m.wloc,'mbar',m.mbar,'U',r.U,'R',r.R,'q',r.q,'enames',{m.enames});
% C: dynamics of the default frame (empty pipes)
m = pf_build_model(p);  r = pf_solve(m);  md = pf_modal(m,r,6);
S.C = struct('Mff',md.Mff,'f',md.f,'T',md.T,'omega',md.omega,'Phi',md.Phi(r.free,:), ...
    'effX',md.effX,'effY',md.effY,'mbar',m.mbar,'enames',{m.enames});
o = p.dyn;  o.node = 3;  o.monNode = 3;  o.monDir = 'X';
Fu = zeros(numel(r.U),1);  Fu(7) = 1;  u = zeros(size(Fu));  u(r.free) = r.Kff\Fu(r.free);
Kd = 1/u(7);  ke = 1/(1/300 + 1/Kd);  mv = 1.5;  v = 30/3.6;
o.P0 = v*sqrt(mv*ke);  o.td = pi*sqrt(mv/ke);  o.Tend = max(1,10*o.td);
dr = pf_dynamic(m,r,o);
S.D = struct('Kd',Kd,'ke',ke,'P0',o.P0,'td',o.td,'peak',dr.peak,'tpeak',dr.tpeak,'ust',dr.ust, ...
    'DAF',dr.DAF,'dt',dr.dt,'a0',dr.a0,'a1',dr.a1,'Vb',max(abs(dr.Vb)),'peakUtil',dr.peakUtil);
fam = {'Step (suddenly applied)',0.05; 'Half-sine pulse (vehicle impact)',md.T(1)/4; ...
       'Half-sine pulse (vehicle impact)',md.T(1); 'Rectangular pulse',md.T(1)/2; 'Triangular pulse (blast)',md.T(1)/4};
S.fam = struct('name',{},'td',{},'DAF',{});
for k = 1:size(fam,1)
    o2 = o;  o2.P0 = 100;  o2.func = fam{k,1};  o2.td = fam{k,2};  o2.Tend = 0.5;  o2.dt = md.T(1)/200;
    d2 = pf_dynamic(m,r,o2);
    S.fam(k) = struct('name',fam{k,1},'td',fam{k,2},'DAF',d2.DAF);
end
o3 = o;  o3.source = 'Ground acceleration X (earthquake)';  o3.PGA = 0.3;  o3.Tend = 10;  o3.dt = 0.002;
d3 = pf_dynamic(m,r,o3);
S.EQ = struct('peak',d3.peak,'tpeak',d3.tpeak,'Vb',max(abs(d3.Vb)),'util',max(d3.peakUtil));
% E: pipe rack
q = p;  q.structure = 'Custom (Structure editor tab)';  q.selfWeight = true;  q.content = 'Crude oil';
m = pf_build_model(q);  r = pf_solve(m);  md = pf_modal(m,r,3);
S.E = struct('nN',size(m.nodes,1),'nE',size(m.elems,1),'ndof',numel(r.U),'nfree',numel(r.free), ...
    'uTop',r.uTop,'maxUtil',r.maxUtil,'maxUtilMember',r.maxUtilMember,'f',md.f,'eq',r.eq, ...
    'vmax',min(r.U(2:3:end)));
fid = fopen(file,'w');  fprintf(fid,'%s',jsonencode(S));  fclose(fid);
fprintf('written %s\n',file);
end

function pf_export_figures(folder)
%PF_EXPORT_FIGURES  Every diagram of the app as PNG (used in the handwritten PDF).
if ~exist(folder,'dir'), mkdir(folder); end
p = pf_default_params();
    function [f,ax] = newfig(w,h)
        f = figure('Visible','off','Color','w','Position',[50 50 w h]);  ax = axes(f);
    end
    function save(f,name)
        exportgraphics(f,fullfile(folder,[name '.png']),'Resolution',160);  close(f);
    end
    function sc = scl(m,r)
        span = max(pf_range(m.nodes(:,1)),pf_range(m.nodes(:,2)));
        sc = 0.12*span/pf_max_defl(m,r,1);  sc = 10^floor(log10(sc))*round(sc/10^floor(log10(sc)));
    end
    function caseFigs(q,tag,ttl)
        m = pf_build_model(q);  r = pf_solve(m);
        [f,ax] = newfig(1000,520);  pf_plot_frame(ax,m,[],1);  title(ax,[ttl ' - frame and loads']);  save(f,[tag '_loads']);
        [f,ax] = newfig(1000,520);  pf_plot_frame(ax,m,r,scl(m,r));
        title(ax,sprintf('%s - deformed shape (x%g)',ttl,scl(m,r)));  save(f,[tag '_deformed']);
        nm = {'Axial force N','Shear force V','Bending moment M'};  sh = {'N','V','M'};
        for k = 1:3
            [f,ax] = newfig(1000,520);  pf_plot_diagram(ax,m,r,nm{k},0);  save(f,[tag '_' sh{k}]);
        end
    end
% 2-D load cases
caseFigs(p,'P100','P = 100 kN at C');
q = p;  q.memLoadTable = {'CD','Global Y',-10};
caseFigs(q,'UDL','P = 100 kN + w = -10 kN/m on CD');
q = p;  q.selfWeight = true;  q.content = 'Water';  q.loadTable = [3 0 0 0];
caseFigs(q,'SW','Self-weight (steel + water)');
q = p;  q.supportMode = 'Flexible (springs)';
caseFigs(q,'SPR','P = 100 kN, spring supports');
q = p;  q.structure = 'Custom (Structure editor tab)';  q.selfWeight = true;  q.content = 'Crude oil';
caseFigs(q,'RACK','Pipe rack 3 bays x 2 tiers');
q = p;  q.structure = 'Custom (Structure editor tab)';
q.custom = pf_template('Pipe bridge truss (Pratt)',struct('nb',6,'nt',1,'B',3,'Ht',3,'brace','None','wp',-6,'Fl',0));
caseFigs(q,'TRUSS','Pipe bridge truss');
% 3-D deformations
q3 = {p,'3D_out_of_plane','3-D: out-of-plane (vehicle) load Fz = 50 kN at C'};
q = p;  q.Fz3 = 0;  q3(end+1,:) = {q,'3D_in_plane','3-D: in-plane P = 100 kN at C'};
q = p;  q.planBrace3 = true;  q.sideBrace3 = true;  q3(end+1,:) = {q,'3D_braced','3-D: Fz = 50 kN, plan + end braces added'};
for k = 1:size(q3,1)
    m3 = pf3_build(q3{k,1});  r3 = pf3_solve(m3);
    ut = r3.U;  ut(repmat(logical([0 0 0 1 1 1]),1,numel(ut)/6)) = 0;
    sc = 0.12*pf_range(m3.nodes(:,1))/max(abs(ut));  sc = 10^floor(log10(sc))*round(sc/10^floor(log10(sc)));
    [f,ax] = newfig(1000,620);  pf3_plot(ax,m3,r3,sc,1);  title(ax,q3{k,3});
    subtitle(ax,sprintf('scale x%g, max |d| = %.3f mm at %s',sc,r3.maxDisp*1e3,r3.maxDispNode));
    save(f,q3{k,2});
end
% mode shapes and dynamic snapshots
m = pf_build_model(p);  r = pf_solve(m);  md = pf_modal(m,r,6);
f = figure('Visible','off','Color','w','Position',[50 50 1500 820]);
tl = tiledlayout(f,2,3,'TileSpacing','compact');
span = pf_range(m.nodes(:,1));
for k = 1:6
    ax = nexttile(tl);
    r2 = r;  r2.U = md.Phi(:,k);  r2.wfac = 0;
    m0 = m;  m0.loads = 0*m.loads;
    pf_plot_frame(ax,m0,r2,0.12*span/pf_max_defl(m,r2,0),1);  legend(ax,'off');
    title(ax,sprintf('Mode %d: f = %.2f Hz (eff. X %.0f%%, Y %.0f%%)',k,md.f(k),100*md.effX(k),100*md.effY(k)));
end
save(f,'MODES');
o = p.dyn;  o.node = 3;  o.monNode = 3;  o.monDir = 'X';
Fu = zeros(numel(r.U),1);  Fu(7) = 1;  u = zeros(size(Fu));  u(r.free) = r.Kff\Fu(r.free);
ke = 1/(1/300 + u(7));  o.P0 = 30/3.6*sqrt(1.5*ke);  o.td = pi*sqrt(1.5/ke);  o.Tend = 0.5;
dr = pf_dynamic(m,r,o);
f = figure('Visible','off','Color','w','Position',[50 50 1500 820]);
tl = tiledlayout(f,2,2,'TileSpacing','compact');
sc = 0.12*span/dr.maxTrans;  sc = 10^floor(log10(sc))*round(sc/10^floor(log10(sc)));
for tt = [0.03 dr.tpeak 0.18 0.30]
    ax = nexttile(tl);  [~,k] = min(abs(dr.t - tt));
    r2 = r;  r2.U = dr.U(:,k);  r2.wfac = 0;  m2 = m;  m2.loads = reshape(dr.Fp,3,[]).'*dr.ft(k);
    pf_plot_frame(ax,m2,r2,sc,1);  legend(ax,'off');
    title(ax,sprintf('t = %.3f s:  u_C = %.3f mm,  F = %.1f kN',dr.t(k),dr.U(7,k)*1e3,o.P0*dr.ft(k)));
end
save(f,'IMPACT_snapshots');
[f,ax] = newfig(1000,420);
yyaxis(ax,'left');  plot(ax,dr.t,dr.um*1e3,'LineWidth',1.5);  ylabel(ax,'u_C (mm)');
yline(ax,dr.ust*1e3,'--','static');
yyaxis(ax,'right');  plot(ax,dr.t,o.P0*dr.ft,'LineWidth',1.2);  ylabel(ax,'impact force (kN)');
grid(ax,'on');  xlabel(ax,'t (s)');
title(ax,sprintf('Vehicle impact at C: peak u_C = %.3f mm, DAF = %.3f',dr.peak*1e3,dr.DAF));
save(f,'IMPACT_history');
fprintf('figures written to %s\n',folder);
end

function pf_export_videos(folder)
%PF_EXPORT_VIDEOS  MP4 animations made with the app's own drawing code:
%   3D_deformation.mp4  - 3-D frame pair, load applied from 0 to 100 % while
%                         the view turns (P = 100 kN in plane + Fz = 50 kN at C)
%   IMPACT_animation.mp4 - vehicle impact at C, Newmark time history
if ~exist(folder,'dir'), mkdir(folder); end
p = pf_default_params();
% ---------------- 3-D deformation
m3 = pf3_build(p);  r3 = pf3_solve(m3);
ut = r3.U;  ut(repmat(logical([0 0 0 1 1 1]),1,numel(ut)/6)) = 0;
sc = 0.12*pf_range(m3.nodes(:,1))/max(abs(ut));  sc = 10^floor(log10(sc))*round(sc/10^floor(log10(sc)));
f = figure('Visible','off','Color','w','Position',[50 50 1280 720]);  ax = axes(f);
v = VideoWriter(fullfile(folder,'3D_deformation.mp4'),'MPEG-4');  v.FrameRate = 30;  v.Quality = 95;  open(v);
nRamp = 90;  nHold = 150;  az0 = -60;
for k = 1:(nRamp+nHold)
    lf = min(1,(k-1)/(nRamp-1));  lf = 0.5 - 0.5*cos(pi*lf);           % smooth start and stop
    pf3_plot(ax,m3,r3,sc,lf);
    view(ax,[az0 + 120*(k-1)/(nRamp+nHold-1), 22]);
    title(ax,sprintf('3-D deformed shape (x%g), load %3.0f %%:  max |d| = %.3f mm at %s', ...
        sc,100*lf,lf*r3.maxDisp*1e3,r3.maxDispNode));
    drawnow;  writeVideo(v,getframe(f));
end
close(v);  exportgraphics(f,fullfile(folder,'3D_deformation_still.png'),'Resolution',120);  close(f);
% ---------------- vehicle impact animation (2-D)
m = pf_build_model(p);  r = pf_solve(m);
o = p.dyn;  o.node = 3;  o.monNode = 3;  o.monDir = 'X';
Fu = zeros(numel(r.U),1);  Fu(7) = 1;  u = zeros(size(Fu));  u(r.free) = r.Kff\Fu(r.free);
ke = 1/(1/300 + u(7));  o.P0 = 30/3.6*sqrt(1.5*ke);  o.td = pi*sqrt(1.5/ke);  o.Tend = 0.35;
dr = pf_dynamic(m,r,o);
span = pf_range(m.nodes(:,1));
sc = 0.12*span/dr.maxTrans;  sc = 10^floor(log10(sc))*round(sc/10^floor(log10(sc)));
f = figure('Visible','off','Color','w','Position',[50 50 1280 720]);
tl = tiledlayout(f,2,1,'TileSpacing','compact');  axF = nexttile(tl,[1 1]);  axH = nexttile(tl);
v = VideoWriter(fullfile(folder,'IMPACT_animation.mp4'),'MPEG-4');  v.FrameRate = 30;  v.Quality = 95;  open(v);
for tt = linspace(0,o.Tend,210)
    [~,k] = min(abs(dr.t - tt));
    r2 = r;  r2.U = dr.U(:,k);  r2.wfac = 0;  m2 = m;  m2.loads = reshape(dr.Fp,3,[]).'*dr.ft(k);  m2.wglob = 0*m.wglob;
    pf_plot_frame(axF,m2,r2,sc,1);  legend(axF,'off');
    title(axF,sprintf('Vehicle impact at C (x%g):  t = %.3f s,  F = %5.1f kN,  u_C = %.3f mm', ...
        sc,dr.t(k),o.P0*dr.ft(k),dr.U(7,k)*1e3));
    cla(axH);  hold(axH,'on');
    plot(axH,dr.t,dr.um*1e3,'Color',[0.8 0.8 0.85],'LineWidth',1.2);
    plot(axH,dr.t(1:k),dr.um(1:k)*1e3,'Color',[0 0.35 0.75],'LineWidth',2);
    plot(axH,dr.t(k),dr.um(k)*1e3,'o','MarkerFaceColor',[0.85 0.25 0.1],'MarkerEdgeColor','k');
    yline(axH,dr.ust*1e3,'--','static','Color',[0.4 0.4 0.4]);
    xlim(axH,[0 o.Tend]);  ylim(axH,[min(0,1.15*min(dr.um*1e3)) 1.15*max(dr.um*1e3)]);
    grid(axH,'on');  box(axH,'on');  xlabel(axH,'t (s)');  ylabel(axH,'u_C (mm)');
    title(axH,sprintf('Newmark time history: peak u_C = %.3f mm, DAF = %.3f',dr.peak*1e3,dr.DAF));
    hold(axH,'off');  drawnow;  writeVideo(v,getframe(f));
end
close(v);  exportgraphics(f,fullfile(folder,'IMPACT_animation_still.png'),'Resolution',120);  close(f);
pf_export_example_videos(folder);
fprintf('videos written to %s\n',folder);
end

function pf_export_example_videos(folder)
%PF_EXPORT_EXAMPLE_VIDEOS  Load-application animations of the two worked examples:
%   RACK_animation.mp4   - pipe rack 3 bays x 2 tiers
%   TRUSS_animation.mp4  - six-panel Pratt pipe-bridge truss
%   The load rises 0 -> 100 %, holds, and falls back, so the clip loops smoothly.
p = pf_default_params();
q1 = p;  q1.structure = 'Custom (Structure editor tab)';  q1.selfWeight = true;  q1.content = 'Crude oil';
q2 = p;  q2.structure = 'Custom (Structure editor tab)';
q2.custom = pf_template('Pipe bridge truss (Pratt)',struct('nb',6,'nt',1,'B',3,'Ht',3,'brace','None','wp',-6,'Fl',0));
cases = {q1,'RACK_animation','Pipe rack, 3 bays x 2 tiers',[1240 800];
         q2,'TRUSS_animation','Pipe-bridge truss, 6 panels',[1280 560]};
nUp = 30;  nHold = 10;                           % 2 s up, 0.67 s hold, 2 s down, 0.67 s hold at 15 fps
lfs = [0.5-0.5*cos(pi*(0:nUp-1)/(nUp-1)), ones(1,nHold), 0.5+0.5*cos(pi*(0:nUp-1)/(nUp-1)), zeros(1,nHold)];
for c = 1:size(cases,1)
    m = pf_build_model(cases{c,1});  r = pf_solve(m);
    span = max(pf_range(m.nodes(:,1)),pf_range(m.nodes(:,2)));
    sc = 0.12*span/pf_max_defl(m,r,1);  sc = 10^floor(log10(sc))*round(sc/10^floor(log10(sc)));
    wh = cases{c,4};
    f = figure('Visible','off','Color','w','Position',[50 50 wh]);  ax = axes(f);
    v = VideoWriter(fullfile(folder,[cases{c,2} '.mp4']),'MPEG-4');  v.FrameRate = 15;  v.Quality = 95;  open(v);
    for k = 1:numel(lfs)
        lf = lfs(k);
        pf_plot_frame(ax,m,r,sc,lf);  legend(ax,'off');
        title(ax,sprintf('%s:  load %3.0f %%,  deformation x%g,  max displacement %.2f mm', ...
            cases{c,3},100*lf,sc,lf*pf_max_defl(m,r,1)*1e3));
        drawnow;  fr = getframe(f);  writeVideo(v,fr);
        if k == nUp, imwrite(fr.cdata,fullfile(folder,[cases{c,2} '_poster.png'])); end
        if mod(k,10) == 0, fprintf('%s: frame %d of %d\n',cases{c,2},k,numel(lfs)); end
    end
    close(v);  close(f);
end
end

function dmax = pf_max_defl(model,res,wf)
%PF_MAX_DEFL  Largest displacement anywhere along the members (joints plus
%   the sag between them), used to choose a sensible plot scale.
xi = linspace(0,1,21);  dmax = 0;
for e = 1:size(model.elems,1)
    q = res.el(e);  d = q.T*res.U(q.dof);  Le = q.L;
    u = (1-xi)*d(1) + xi*d(4);
    if model.truss(e)
        v = (1-xi)*d(2) + xi*d(5);
    else
        v = (1-3*xi.^2+2*xi.^3)*d(2) + Le*(xi-2*xi.^2+xi.^3)*d(3) ...
          + (3*xi.^2-2*xi.^3)*d(5) + Le*(-xi.^2+xi.^3)*d(6);
    end
    w = wf*model.wloc(e,:);  xs = xi*Le;  EI = model.E*model.I(e);
    if any(w)
        u = u + w(1)*xs.*(Le-xs)/(2*model.E*model.A(e));
        if model.truss(e), v = v + w(2)*xs.*(Le^3 - 2*Le*xs.^2 + xs.^3)/(24*EI);
        else, v = v + w(2)*xs.^2.*(Le-xs).^2/(24*EI); end
    end
    dmax = max(dmax,max(hypot(u,v)));
end
dmax = max(dmax,eps);
end


function r = pf_range(x)
%PF_RANGE  max(x) - min(x). Replaces RANGE, which needs the Statistics toolbox.
r = max(x(:)) - min(x(:));
end
