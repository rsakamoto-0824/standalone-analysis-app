function capture_app_screens(edition, only)
% 手順書用の画面画像を、実際のアプリを同梱サンプルで操作して撮影する。
%   capture_app_screens            配布版（通常版）の画面を撮る（利用手順書・ビルド利用手順書で使用）
%   capture_app_screens('pro', {'56-conditions-swing', '60-period-search', '70-expanded-pro-fit', '78-doe-pro', ...
%       '81-data-pro-sets', '93-data-pro-alluvial', '82-data-pro-pca', '83-conditions-generic-pro', '84-search-results', '85-ebm-shapes', '66-wordcloud', ...
%       '88-variables-qualitative', '89-sobol', '90-causal', '91-bayes', '92-copula', ...
%       '94-missing-values', '95-time-cv', '96-quantile-band', '97-shap-interaction', '99-settings-odbc', '100-odbc-sql'})
%                                  Pro版だけの画面（swingperiodic・周期の探索範囲・カーブ評価・拡張計画・データのグラフ・
%                                  ブースティングとハイパーパラメータ探索・ワードクラウド）を撮る。only に名前を渡すと、その画像だけ保存する
% 利用環境は Windows のため、Mac 特有の表示を画像に含めない。
%   ・exportapp はアプリの中身だけを書き出し、ウィンドウの枠（タイトルバー・閉じるボタン）を含まない。
%   ・開発用の例外で起動したときの「検証用 R2022b」の注意は、利用者の Windows 画面には出ないため撮影前に除く。
%   ・端末のフォルダ名が写る欄は、Windows の例の値に置き換えて撮る。
% 学習は実際の fitrgp を使う。R2025b 以外では SHAP だけ代替計算へ差し替える（tests/approximate_shap_for_check.m）。
% 設定とログは一時フォルダへ保存し、利用者の設定を変更しない。
source_folder = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(fileparts(source_folder)));
images = fullfile(fileparts(source_folder), 'images');
addpath(fullfile(root, 'core'), fullfile(root, 'app'), fullfile(root, 'tests'));
if nargin < 1, edition = 'standard'; end
if nargin < 2, only = {}; end
PAUSE_SECONDS = 1.2;
DEVELOPMENT_ONLY_TEXT = '検証用';
EXAMPLE_FOLDER = 'C:\work\analysis';
EXAMPLE_SETTINGS_TEXT = '設定ファイル: C:\Users\(ユーザー名)\AppData\...\StandaloneAnalysisApp\settings.json';
work = tempname; mkdir(work); cleanup_work = onCleanup(@() rmdir(work, 's'));
sample = fullfile(root, 'samples', 'ProcessInsight_Samples.xlsx');
window = uifigure('Position', [40, 40, AnalysisController.WINDOW_SIZE], 'Visible', 'on');
cleanup_window = onCleanup(@() delete(window));
app = AnalysisController(window, edition, work);
app.AlertFcn = @(text, title_text, icon) fprintf('%s [%s] %s\n', title_text, icon, text);
if ~app.IsTargetRelease
    services = app.Services; services.Shap = @approximate_shap_for_check; services.Denoise = @approximate_denoise_for_check;
    app.Services = services;
end

app.selectPage('home'); snap('50-home');

% --- APC：4ステップ ---
app.selectPage('apc'); apc = app.page('apc'); apc.openSample(); snap('51-data-step');
% ① の「グラフで傾向を見る」：単変量の傾向（文字の列 Lot で色分け）。
apc.DataTabs.SelectedTab = apc.DataTabs.Children(2); explorer = apc.Explorer;
explorer.configure(struct('Kind', 'trend', 'X', explorer.RECORD, 'Y', 'CD_X', 'Color', 'Lot')); explorer.draw(); snap('80-data-trend');
% 経路ごとの可視化（2026-12-03 から通常版でも使う）：Lot → SIN_TH → CD_X の Sankey Diagram。
explorer.configure(struct('Kind', 'sankey', 'Columns', {{'Lot', 'SIN_TH', 'CD_X'}}, 'Color', explorer.NO_COLOR)); explorer.draw(); snap('98-data-paths');
if strcmp(edition, 'pro')
    explorer.configure(struct('Kind', 'sets', 'Columns', {{'Lot', 'SIN_TH', 'CD_X'}}, 'Color', 'RESIST_TH', 'ColorMode', 'numeric')); explorer.draw(); snap('81-data-pro-sets');
    explorer.configure(struct('Kind', 'alluvial', 'Columns', {{'Lot', 'SIN_TH', 'CD_X'}}, 'Color', explorer.NO_COLOR)); explorer.draw(); snap('93-data-pro-alluvial');
    explorer.configure(struct('Kind', 'pca', 'Columns', {{'SIN_TH', 'SIN_RN', 'NSG_TH', 'RESIST_TH'}}, 'Color', 'Lot', 'ColorMode', 'auto'));
    explorer.draw(); snap('82-data-pro-pca');
end
apc.DataTabs.SelectedTab = apc.DataTabs.Children(1);
apc.selectTargets({'CD_X', 'CD_Y'}); apc.Steps.SelectedTab = apc.StepTabs.Variables; snap('52-variables-apc');
apc.Kernels.Value = {'squaredexponential', 'matern52'}; apc.Kernels.ValueChangedFcn([], []);
apc.Steps.SelectedTab = apc.StepTabs.Conditions; snap('55-conditions');
apc.runModeling(); apc.selectRow(1); snap('57-results');
chart_tabs = apc.Result.ChartTabs.Children; apc.Result.ChartTabs.SelectedTab = chart_tabs(strcmp({chart_tabs.Title}, 'SHAP 分布')); snap('58-results-shap');
% SHAP依存図の色を、別の説明変数へ切り替えた状態を撮る。
dependence = chart_tabs(strcmp({chart_tabs.Title}, 'SHAP 依存: SIN_TH')); apc.Result.ChartTabs.SelectedTab = dependence;
selector = findobj(dependence, 'Type', 'uidropdown'); selector.Value = find(strcmp(apc.Records{1}.InputNames, 'NSG_TH'));
selector.ValueChangedFcn(selector, []); snap('74-shap-color');
apc.Result.showTable(apc.TABLE_OUTPUT); snap('75-output-table');
model_path = fullfile(work, 'Train_Model_CD_X.mat'); apc.saveSelectedTo(model_path); snap('59-results-verification');

% --- Swing Curve ---
app.selectPage('swing'); swing = app.page('swing'); swing.openSample(); swing.selectTargets({'CD_X'});
swing.setSwingVariables(swing.MODE_WITH, 'RESIST_TH', {'SIN_TH', 'SIN_RN', 'NSG_TH'});
swing.Steps.SelectedTab = swing.StepTabs.Variables; snap('53-variables-swing');
if strcmp(edition, 'pro')
    % swingperiodic と周期の探索範囲は Pro 版だけの選択肢。
    swing.Kernels.Value = {'swingperiodic'}; swing.Kernels.ValueChangedFcn([], []);
    swing.Steps.SelectedTab = swing.StepTabs.Conditions; snap('56-conditions-swing');
    swing.Source.open(sample, 'Swing_NoBase', 1); swing.selectTargets({'CD_X'});
    swing.setSwingVariables(swing.MODE_WITHOUT, 'RESIST_TH'); swing.runModeling();
    chart_tabs = swing.Result.ChartTabs.Children; swing.Result.ChartTabs.SelectedTab = chart_tabs(startsWith({chart_tabs.Title}, '周期探索')); snap('60-period-search');
    % Pro版だけの画面（レジスト膜厚のSHAPのカーブ評価）。
    swing.ExpandButton.Value = true; swing.ExpandButton.ValueChangedFcn([], []);
    swing.Result.ChartTabs.SelectedTab = chart_tabs(contains({chart_tabs.Title}, 'RESIST_TH')); snap('70-expanded-pro-fit');
    swing.ExpandButton.Value = false; swing.ExpandButton.ValueChangedFcn([], []);
else
    % 通常版：カーネルに swingperiodic がなく、周期の探索範囲も出ない。
    swing.Steps.SelectedTab = swing.StepTabs.Conditions; snap('77-conditions-swing-standard');
end

% --- 汎用回帰 ---
app.selectPage('generic'); generic = app.page('generic'); generic.openSample();
generic.selectPredictors({'X1', 'X2', 'X3'}); generic.selectTargets({'Y1'});
generic.Steps.SelectedTab = generic.StepTabs.Variables; snap('54-variables-generic');
generic.Regressors.linear.Value = true; generic.Regressors.pls.Value = true;
generic.Regressors.forest.Value = true; generic.Regressors.bagging.Value = true; generic.Regressors.bagging.ValueChangedFcn([], []);
generic.Steps.SelectedTab = generic.StepTabs.Conditions; snap('71-conditions-generic');
generic.runModeling(); chart_tabs = generic.Result.ChartTabs.Children;
generic.Result.ChartTabs.SelectedTab = chart_tabs(startsWith({chart_tabs.Title}, '条件の比較')); snap('72-results-generic');
% 変数重要度：PLS の行を選び、Permutation Importance と VIP を表示する。
regressors = cellfun(@(record) record.Condition.Regressor, generic.Records, 'UniformOutput', false);
generic.selectRow(find(strcmp(regressors, 'pls'), 1, 'last')); chart_tabs = generic.Result.ChartTabs.Children;
generic.Result.ChartTabs.SelectedTab = chart_tabs(strcmp({chart_tabs.Title}, generic.CHART_VIP)); snap('87-importance');
if strcmp(edition, 'pro')
    % Pro 版：ブースティング系の方式と、XGBoost のハイパーパラメータのグリッドサーチ。
    for name = fieldnames(generic.Regressors)', generic.Regressors.(name{1}).Value = false; end
    for name = {'ebm', 'xgboost'}, generic.Regressors.(name{1}).Value = true; end
    generic.Regressors.xgboost.ValueChangedFcn([], []);
    for name = {'Interactions', 'LearningRate'}, generic.Hyper.setCandidates('ebm', name{1}, []); end
    generic.Hyper.selectMethod('xgboost'); generic.Hyper.setMode('grid');
    generic.Steps.SelectedTab = generic.StepTabs.Conditions; snap('83-conditions-generic-pro');
    generic.ComputeShap.Value = false; generic.runModeling();
    records = generic.Records; regressors = cellfun(@(record) record.Condition.Regressor, records, 'UniformOutput', false);
    generic.selectRow(find(strcmp(regressors, 'xgboost'), 1, 'last'));
    chart_tabs = generic.Result.ChartTabs.Children; generic.Result.ChartTabs.SelectedTab = chart_tabs(strcmp({chart_tabs.Title}, generic.CHART_SEARCH_TRACE));
    snap('84-search-results');
    generic.selectRow(find(strcmp(regressors, 'ebm'), 1, 'last'));
    chart_tabs = generic.Result.ChartTabs.Children; generic.Result.ChartTabs.SelectedTab = chart_tabs(strcmp({chart_tabs.Title}, generic.CHART_EBM_SHAPES));
    snap('85-ebm-shapes');
    generic.Hyper.setMode('none');
end

% --- 炉内補間 ---
app.selectPage('furnace'); furnace = app.page('furnace'); furnace.openSample();
furnace.Steps.SelectedTab = furnace.StepTabs.Columns; snap('63-furnace-columns');
furnace.Steps.SelectedTab = furnace.StepTabs.Conditions; snap('73-furnace-conditions');
furnace.run(); snap('64-furnace-results');
chart_tabs = furnace.Result.ChartTabs.Children; furnace.Result.ChartTabs.SelectedTab = chart_tabs(strcmp({chart_tabs.Title}, '内部Slot検証のRMSE'));
snap('86-furnace-rmse');

% --- 推定・SHAP ---
app.selectPage('predict'); predict_page = app.page('predict');
predict_page.openModel(model_path); predict_page.Source.open(sample, 'Predict_SHAP', 1);
predict_page.Actual.Value = 'CD_X'; predict_page.run(); snap('61-predict');
predict_page.Result.showTable(predict_page.TABLE_OUTPUT); snap('76-predict-output');
% 推定と SHAP は1つの画面。起動中に学習したモデルでも、SHAP の分布と依存図を表示する。
[~, ids] = app.Models.list(); predict_page.selectModel(ids(1)); predict_page.Actual.Value = '(実測値なし)'; predict_page.run();
chart_tabs = predict_page.Result.ChartTabs.Children;
predict_page.Result.ChartTabs.SelectedTab = chart_tabs(find(startsWith({chart_tabs.Title}, 'SHAP 依存'), 1)); snap('62-shap-page');
if strcmp(edition, 'pro')
    % Pro 版：質的変数（Lot）と加法カーネルの GPR、Sobol 感度解析・因果探索・階層ベイズ。
    app.selectPage('generic'); generic.Source.open(sample, 'APC', 1); generic.selectPredictors({'SIN_TH', 'RESIST_TH', 'Lot'});
    generic.selectTargets({'CD_X'}); generic.Qualitative.Value = {'Lot'}; generic.Qualitative.ValueChangedFcn([], []);
    generic.Steps.SelectedTab = generic.StepTabs.Variables; snap('88-variables-qualitative');
    for name = fieldnames(generic.Regressors)', generic.Regressors.(name{1}).Value = false; end
    generic.Regressors.gpr.Value = true; generic.Kernels.Value = {'additive'}; generic.Kernels.ValueChangedFcn([], []);
    generic.ComputeShap.Value = false; generic.runModeling();
    % 欠損値の扱い・時系列の交差検証・分位点の重ね描き・SHAP の交互作用：空欄のある合成データ（T は時間の順）。
    rng(11); n = 60; t = (1:n)'; x = rand(n, 3); y = 2 * x(:, 1) + x(:, 2) .* x(:, 3) + 0.05 * t / n + 0.1 * randn(n, 1);
    missing_csv = fullfile(work, 'missing.csv'); file_id = fopen(missing_csv, 'w'); fprintf(file_id, 'T,X1,X2,X3,Y1\n');
    for row = 1:n
        cells = {sprintf('%d', t(row)), sprintf('%.6f', x(row, 1)), sprintf('%.6f', x(row, 2)), sprintf('%.6f', x(row, 3)), sprintf('%.6f', y(row))};
        if ismember(row, [5, 17, 33]), cells{3} = ''; end
        if ismember(row, [8, 40]), cells{5} = ''; end
        fprintf(file_id, '%s\n', strjoin(cells, ','));
    end
    fclose(file_id);
    generic.Source.open(missing_csv, 1, 1); generic.Qualitative.Value = {}; generic.selectPredictors({'X1', 'X2', 'X3'}); generic.selectTargets({'Y1'});
    generic.MissingPanel.setRule('Y1', 'drop'); generic.MissingPanel.setRule('X2', 'mean');
    generic.Steps.SelectedTab = generic.StepTabs.Data; generic.DataTabs.SelectedTab = generic.DataTabs.Children(3); snap('94-missing-values');
    generic.DataTabs.SelectedTab = generic.DataTabs.Children(1);
    for name = fieldnames(generic.Regressors)', generic.Regressors.(name{1}).Value = false; end
    generic.Regressors.linear.Value = true; generic.Regressors.linear.ValueChangedFcn([], []);
    generic.UseCrossValidation.Value = true; generic.Folds.Value = 3; generic.SplitMode.Value = generic.SPLIT_TIME;
    generic.SplitOrder.Value = 'T'; generic.SplitMode.ValueChangedFcn([], []);
    generic.Steps.SelectedTab = generic.StepTabs.Conditions; snap('95-time-cv');
    generic.SplitMode.Value = generic.SPLIT_RANDOM; generic.UseCrossValidation.Value = false; generic.SplitMode.ValueChangedFcn([], []);
    generic.LossChoice.Value = generic.LOSS_QUANTILE; generic.LossChoice.ValueChangedFcn([], []);
    for tau = [0.1, 0.5, 0.9], generic.QuantileLevel.Value = tau; generic.runModeling(); end
    generic.selectRow(numel(generic.Records)); band_tabs = generic.Result.ChartTabs.Children;
    generic.Result.ChartTabs.SelectedTab = band_tabs(strcmp({band_tabs.Title}, generic.CHART_QUANTILE_SORTED)); snap('96-quantile-band');
    % SHAP の交互作用は、交互作用を表せる GPR（squaredexponential）で求める（Y1 は X2 × X3 の積を含む）。
    generic.LossChoice.Value = generic.LOSS_SQUARED; generic.LossChoice.ValueChangedFcn([], []);
    generic.Regressors.linear.Value = false; generic.Regressors.gpr.Value = true; generic.Kernels.Value = {'squaredexponential'};
    generic.Kernels.ValueChangedFcn([], []); generic.runModeling(); generic.selectRow(numel(generic.Records));
    generic.computeShapInteractionForSelected(); snap('97-shap-interaction');
    app.selectPage('sobol'); sobol = app.page('sobol'); sobol.selectSource('data'); sobol.Source.open(sample, 'APC', 1);
    sobol.selectColumns('CD_X', {'SIN_TH', 'SIN_RN', 'NSG_TH', 'RESIST_TH'}); sobol.run(); snap('89-sobol');
    app.selectPage('causal'); causal = app.page('causal'); causal.Source.open(sample, 'APC', 1);
    causal.selectColumns({'SIN_TH', 'SIN_RN', 'NSG_TH', 'RESIST_TH', 'CD_X'}); causal.Method.Value = 'lingam';
    % 事前の知識の例：露光後に測る CD_X が、前の工程のレジスト膜厚 RESIST_TH の原因になることはない。
    causal.setKnowledge({'CD_X', 'forbidden', 'RESIST_TH'}); causal.run();
    % ④ の事前の知識の表が見えるよう、左の列を下までスクロールして撮る。
    causal_left = findobj(causal.Body, 'Type', 'uigridlayout', 'Scrollable', 'on'); scroll(causal_left(1), 'bottom'); drawnow; snap('90-causal');
    app.selectPage('bayes'); bayes = app.page('bayes'); bayes.Source.open(sample, 'APC', 1);
    bayes.selectColumns('CD_X', {'RESIST_TH'}, 'Lot'); bayes.run(); snap('91-bayes');
    app.selectPage('copula'); copula = app.page('copula'); copula.selectMode('spec');
    copula.setSpec({'A', '正規', 0, 1, []; 'B', '一様', 0, 10, []; 'C', '対数正規', 0, 0.5, []}, [1, 0.6, 0.2; 0.6, 1, 0.4; 0.2, 0.4, 1], 'spearman');
    copula.SampleCount.Value = 3000; copula.run(); snap('92-copula');
end

% --- 実験計画・ワードクラウド・設定・Help ---
app.selectPage('doe'); design = app.page('doe'); design.run(); design.Result.showCharts(); snap('65-doe');
design.Result.showTable(design.TABLE_METRICS); snap('79-doe-metrics');
if strcmp(edition, 'pro')
    % 既存の計画に点を追加する拡張計画は Pro 版だけ。
    design.Method.Value = design.METHODS{4}; design.Method.ValueChangedFcn([], []);
    design.Source.open(sample, 'DOE_Existing', 1); design.Runs.Value = 8; design.run(); snap('78-doe-pro');
end
if strcmp(edition, 'pro')
    % ワードクラウドは Pro 版だけ。形と色を変えた例を撮る。
    app.selectPage('words'); words = app.page('words'); words.loadText(fullfile(root, 'samples', 'sample_wordcloud.txt'));
    words.setStyle(struct('Shape', 'rectangle', 'Scheme', 'gradient', 'Palette', 'turbo')); words.run(); snap('66-wordcloud');
end
% 設定画面の画像には、撮影した端末のフォルダ名を写さない（表示だけを例の値へ置き換える）。
app.selectPage('settings'); settings_page = app.page('settings');
actual_folder = settings_page.Fields.SaveFolder.Value; actual_path = settings_page.PathInfo.Text;
settings_page.Fields.SaveFolder.Value = EXAMPLE_FOLDER; settings_page.PathInfo.Text = EXAMPLE_SETTINGS_TEXT;
snap('67-settings');
settings_page.Fields.SaveFolder.Value = actual_folder; settings_page.PathInfo.Text = actual_path;
if strcmp(edition, 'pro')
    % ODBC の設定（Pro 版）：例の DSN・ユーザー名。パスワードは伏せ字で、設定ファイルには保存しない。
    settings_page.Fields.OdbcDsn.Value = 'FabDB'; settings_page.Fields.OdbcUser.Value = 'reader'; settings_page.setPassword('example');
    settings_grid = findobj(settings_page.Body, 'Type', 'uigridlayout', 'Scrollable', 'on');
    drawnow; pause(PAUSE_SECONDS); scroll(settings_grid(1), 'bottom'); drawnow; pause(PAUSE_SECONDS);  % 描き終わってから下までスクロールする
    settings_page.Fields.SaveFolder.Value = EXAMPLE_FOLDER; settings_page.PathInfo.Text = EXAMPLE_SETTINGS_TEXT;
    snap('99-settings-odbc');
    settings_page.Fields.SaveFolder.Value = actual_folder; settings_page.PathInfo.Text = actual_path; settings_page.save();
    % SQL のウィンドウ：実際のデータベースの代わりに、例の表を返す関数で撮る。
    services = app.Services; services.Query = @exampleQuery; app.Services = services;
    app.selectPage('generic'); generic.Source.openQuery(); query_window = generic.Source.QueryWindow;
    query_window.setSql(sprintf(['-- ロットごとの膜厚と CD\nSELECT lot_id, AVG(resist_th) AS resist_th, AVG(cd_x) AS cd_x, COUNT(*) AS n\n' ...
        'FROM measurements\nWHERE process = ''LITHO'' AND measured_at >= ''2026-11-01''\nGROUP BY lot_id\nORDER BY lot_id;']));
    query_window.run();
    if isempty(only) || any(strcmp(only, '100-odbc-sql'))
        drawnow; pause(PAUSE_SECONDS * 6); drawnow; exportapp(query_window.Window, fullfile(images, '100-odbc-sql.png')); fprintf('saved %s\n', '100-odbc-sql');
    end
    delete(query_window);
end
app.selectPage('help'); snap('68-help');
settings_page.Fields.Theme.Value = 'ダーク'; settings_page.save();
app.selectPage('apc'); snap('69-dark-theme');

    function result = exampleQuery(~, ~, ~, ~)
        % 手順書の撮影用の例の結果（実際のデータベースには接続しない）。
        lots = "Lot-" + string((1:6)'); result = struct('Headers', {{'lot_id', 'resist_th', 'cd_x', 'n'}}, ...
            'Cells', {[cellstr(lots), num2cell([800 + 10 * (1:6)', 48 + 0.4 * (1:6)', repmat(20, 6, 1)])]}, 'Truncated', false);
    end
    function snap(name)
        if ~isempty(only) && ~any(strcmp(only, name)), return; end
        page = app.page(app.Navigation.SelectedKey); lines = page.Status.Value;
        page.Status.Value = lines(~contains(lines, DEVELOPMENT_ONLY_TEXT));
        drawnow; pause(PAUSE_SECONDS);
        exportapp(window, fullfile(images, [name '.png']));
        fprintf('saved %s\n', name);
    end
end
