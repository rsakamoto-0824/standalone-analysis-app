function controller = launch_analysis_app(edition)
% アプリの起動口。MATLABのコマンドウィンドウから、または配布版の入口として使う。
%   launch_analysis_app            既定の版で起動
%   launch_analysis_app('pro')     Pro版の画面を確認（ソース実行時のみ切替可能）
app_folder = fileparts(mfilename('fullpath'));
if ~isdeployed
    project_root = fileparts(app_folder);
    addpath(fullfile(project_root, 'core'), fullfile(project_root, 'app'));
end
if nargin < 1, edition = app_edition(); end
require_r2025b();
icon_path = fullfile(app_folder, 'assets', 'pitool-icon.png');
splash = createStartupSplash(app_folder, icon_path, edition);
splash_cleanup = onCleanup(@() deleteWindow(splash));
splash.Visible = 'on';
drawnow;

window = uifigure('Name', AnalysisController.APP_NAME, ...
    'Position', [80, 60, AnalysisController.WINDOW_SIZE], 'Visible', 'off');
try
    setWindowIcon(window, icon_path);
    controller = AnalysisController(window, edition);
    window.UserData = controller;
    movegui(window, 'center');
    window.Visible = 'on';
catch err
    deleteWindow(window);
    rethrow(err);
end
clear splash_cleanup;
if isdeployed
    % 配布版では、ウィンドウを閉じるまでアプリを終了させない。
    waitfor(window);
end
end

function splash = createStartupSplash(app_folder, icon_path, edition)
% HTMLのアニメーションは画面側で動くため、起動中にMATLABのタイマーを使わない。
SPLASH_SIZE = [620, 336];
NAVY = [16, 39, 69] / 255;
splash = uifigure('Name', AnalysisController.APP_NAME, 'Color', NAVY, ...
    'Position', [80, 60, SPLASH_SIZE], 'Visible', 'off', 'Resize', 'off', ...
    'Tag', 'ProcessInsightStartup');
try
    setWindowIcon(splash, icon_path);
    layout = uigridlayout(splash, [1, 1], 'Padding', [0, 0, 0, 0]);
    source = fullfile(app_folder, 'startup_splash.html');
    if isfile(source)
        uihtml(layout, 'HTMLSource', source, 'Data', edition);
    else
        uilabel(layout, 'Text', [AnalysisController.APP_NAME ' を起動中…'], ...
            'FontColor', [1, 1, 1], 'FontSize', 22, 'HorizontalAlignment', 'center');
    end
    movegui(splash, 'center');
catch err
    deleteWindow(splash);
    rethrow(err);
end
end

function setWindowIcon(window, icon_path)
if isfile(icon_path), window.Icon = icon_path; end
end

function deleteWindow(window)
if isvalid(window), delete(window); end
end
