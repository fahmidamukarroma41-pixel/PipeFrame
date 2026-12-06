# PipeFrame Analyzer

CE 7405 Statically Indeterminate Structures, Fall 2026, Louisiana State University.
Author: Fahmida Mukarroma. Instructor: Dr. Yen-Fang Su.

PipeFrame Analyzer analyses braced steel pipe support frames by the direct stiffness method. It covers:
- static analysis with joint loads, distributed member loads and self-weight with pipe contents
- rigid or spring supports
- stress, Euler buckling and drift checks
- a 3-D model of the double frame
- natural frequencies and mode shapes
- Newmark time histories, including vehicle impact
- a structure editor (pipe racks, trusses, portals)
- parametric studies
- export of OpenSees scripts

Its results agree with OpenSees on 733 values from 5 models to better than 1e-6 %.

**Try it on a phone or in a browser:** https://fahmidamukarroma41-pixel.github.io/PipeFrame/

## Files

| File | Description |
|---|---|
| `PipeFrameAdvanced.m` | Complete MATLAB tool (one file): GUI, 2-D and 3-D solvers, modal and Newmark analysis, structure editor, validation suite, OpenSees export |
| `webapp/solver.js` | JavaScript analysis engine used by the web version |
| `webapp/app.html` | Web user interface (loads `solver.js`) |
| `index.html` | Single-file build of the web app (published with GitHub Pages) |

## Run the MATLAB tool

1. You need MATLAB R2020b or newer (tested in R2026b). No toolboxes are needed, and MATLAB Online also works.
2. Download `PipeFrameAdvanced.m` and put it in the MATLAB current folder.
3. Type `PipeFrameAdvanced` in the Command Window.

Command-line modes:

```matlab
PipeFrameAdvanced('validate')   % 30 closed-form validation checks
PipeFrameAdvanced('selftest')   % validation + OpenSees example scripts and comparison
PipeFrameAdvanced('figures')    % export all diagrams to app_figures/
PipeFrameAdvanced('videos')     % export animations (.mp4)
PipeFrameAdvanced('report')     % step-by-step text report
```

The OpenSees tab is optional. It needs Python 3 and OpenSeesPy (`pip install openseespy`). Inside the app, the **Find Python** and **Install OpenSeesPy** buttons set this up.

## Run the web version

Open the link above, or open `index.html` in any modern browser. Nothing has to be installed.

## Quick example

Keep the default "Braced pipe frame (sketch)", which has P = 100 kN at joint C. The app should show:
- drift u_C = 0.752 mm
- maximum utilisation 0.078 (brace CE)
- N/Pcr = 0.585
- f1 = 26.84 Hz
