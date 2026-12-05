classdef ModelingPage < AppPage
    % APC・Swing Curve・汎用回帰の学習画面。
    % ① データ → ② 変数 → ③ 条件・実行 → ④ 結果の比較・保存 の順に、上のタブを左から進む。
    properties (SetAccess = private)
        Kind
        Steps
        StepTabs = struct()
        Source
        Preview
        DataTabs
        Explorer
        % 欠損値（空欄）の扱いを列ごとに選ぶ欄（①の「欠損値の扱い」タブ）。
        MissingPanel
        Targets
        Mapper = []
        SwingMode = []
        ResistColumn = []
        Underlayers = []
        Predictors = []
        Qualitative = []
        Order = {}
        OrderInfo = []
        MappingTable
        SelectionState
        Regressors = struct()
        PlsComponents = []
        TreeCount = []
        % 損失関数（GPR 以外）と分位点 τ、CatBoost の並べ替え列（Pro 版）。
        LossChoice = []
        QuantileLevel = []
        CatBoostOrder = []
        % 交差検証の分け方（ランダム／時系列）と時系列の順の列（Pro 版）。
        SplitMode = []
        SplitOrder = []
        Hyper = []
        Kernels
        FitInfo
        Period = struct()
        Folds
        Seed
        UseCrossValidation
        ComputeShap
        Plan
        RunButton
        ModelTable
        ResultGrid
        ExpandButton
        Result
        Records = {}
        SelectedRow = 0
        RunSequence = 0
        % 一覧の表示順（表示の行 → Records の番号）。目的変数ごとに、実行・精度の順位の順で並べる。
        RowOrder = []
    end
    properties (Access = private)
        SelectedOrderRow = 0
    end
    properties (Constant)
        TITLES = struct('apc', 'APC 学習', 'swing', 'Swing Curve学習', 'generic', '汎用回帰学習')
        SAMPLE_SHEETS = struct('apc', 'APC', 'swing', 'Swing_Base', 'generic', 'Generic')
        SAMPLE_FILE = 'ProcessInsight_Samples.xlsx'
        MODE_WITHOUT = '下地なし（膜厚のみ）'
        MODE_WITH = '下地あり（膜厚＋下地の説明変数）'
        DEFAULT_TARGET_NAMES = ["cd", "y", "膜厚", "屈折率"]
        DEFAULT_FOLDS = 5
        MODEL_TABLE_HEIGHT = 150
        SELECTED_ROW_COLOR = [0.80, 0.90, 1.00]
        CHART_COMPARISON = '条件の比較（RMSE）'
        CHART_QUANTILE_SORTED = '分位点の重ね描き（予測の範囲）'
        CHART_SHAP_INTERACTION = 'SHAP交互作用の強さ'
        CHART_SHAP_INTERACTION_PAIRS = 'SHAP交互作用の依存図'
        TABLE_SHAP_INTERACTION = 'SHAP交互作用（組ごと）'
        TABLE_SHAP_INTERACTION_ROWS = 'SHAP交互作用（行ごと）'
        SHAP_INTERACTION_ROWS = 100
        SHAP_INTERACTION_BACKGROUND = 50
        SHAP_INTERACTION_MAX_FEATURES = 10
        SHAP_INTERACTION_PAIR_CHARTS = 3
        CHART_QUANTILE_ROWS = '分位点の重ね描き（行の順）'
        TABLE_QUANTILE = '分位点の重ね描き'
        CHART_PERIOD = '周期探索（周辺尤度）'
        TABLE_VERIFICATION = '保存後検証'
        TABLE_OUTPUT = '予測・SHAPの出力（入力と並べた表）'
        TABLE_SEARCH = 'ハイパーパラメータ探索'
        TABLE_HYPERPARAMETERS = 'ハイパーパラメータ'
        CHART_SEARCH_TRACE = '探索の推移'
        CHART_SEARCH_EFFECT = 'パラメータと精度'
        CHART_EBM_SHAPES = 'EBMの形（各変数の効果）'
        CHART_PERMUTATION = 'Permutation Importance'
        CHART_VIP = 'VIP（PLS）'
        TABLE_IMPORTANCE = '変数重要度'
        PERMUTATION_REPEATS = 5
        REGRESSOR_LABELS = struct('gpr', 'ガウス過程回帰（GPR）', 'linear', '重回帰', 'pls', 'PLS回帰', 'forest', 'ランダムフォレスト', ...
            'bagging', 'バギング木', 'ebm', 'EBM（GA2M）', 'xgboost', 'XGBoost', 'lightgbm', 'LightGBM', 'catboost', 'CatBoost')
        MAX_SHAPE_CHARTS = 9
        LOSS_SQUARED = '二乗誤差（平均を予測）'
        LOSS_QUANTILE = '分位点（ピンボール損失。分位点回帰）'
        DEFAULT_QUANTILE = 0.9
        ORDER_NONE = '（指定しない：乱数の順）'
        SPLIT_RANDOM = 'ランダムに分ける'
        SPLIT_TIME = '時系列（前の行で学習）'
        TIME_BY_ROWS = '(行の順番)'
        OUTPUT_FILE_PREFIX = 'Prediction_SHAP'
    end
    methods
        function page = ModelingPage(app, parent, kind)
            page@AppPage(app, parent);
            page.Kind = kind;
            page.Steps = uitabgroup(page.Body);
            page.buildDataStep(); page.buildVariableStep(); page.buildConditionStep(); page.buildResultStep();
            page.updateSelectionState(); page.conditionsChanged();
            page.message('「① データを開く」から始めます。手元にデータがない場合は「サンプルデータを開く」で試せます。');
        end

        % ---------- ② 変数（テストからも使う操作の入口） ----------
        function selectTargets(page, names)
            page.Targets.Value = cellstr(string(names(:)')); page.variablesChanged();
        end
        function setSwingVariables(page, mode, resist_column, underlayers)
            if nargin < 4, underlayers = {}; end
            page.SwingMode.Value = mode; page.ResistColumn.Value = resist_column;
            page.Underlayers.Value = cellstr(string(underlayers(:)')); page.variablesChanged();
        end
        function selectPredictors(page, names)
            page.Predictors.Value = cellstr(string(names(:)')); page.Order = {}; page.variablesChanged();
        end
        function movePredictor(page, row, step)
            % 汎用回帰の説明変数の順序を、1行ずつ上（-1）または下（+1）へ動かす。
            target = row + step;
            if row < 1 || row > numel(page.Order) || target < 1 || target > numel(page.Order), return; end
            page.Order([row, target]) = page.Order([target, row]); page.SelectedOrderRow = target;
            page.variablesChanged();
        end

        % ---------- ③ 実行 ----------
        function runModeling(page)
            dialog = [];
            try
                % ボタンを押したらすぐに進捗バーを表示する（入力の読取りにも時間がかかる場合があるため）。
                dialog = page.App.startProgress('モデリング・SHAP評価', '入力データと条件を確認しています。', true);
                % 列対応は実行のたびに自動で確認する（数値でない値・空欄・重複・目的変数との重なり）。
                try
                    page.validateVariables();
                catch err
                    page.goTo('Variables'); rethrow(err);
                end
                [data, missing_report] = page.workingData(); settings = page.settings();
                if settings.Bins > 0, validate_bin_count(settings.Bins, 'AnalysisApp'); end
                [inputs, responses, names, targets, levels] = modeling_input_data(data, page.currentMapping(), page.Targets.Value, page.qualitativeColumns());
                conditions = page.conditions(numel(names), levels);
                folds = page.validationFolds(numel(conditions));
                page.checkRowCount(size(inputs, 1), folds);
                period_options = page.periodOptions();
                options = struct('Folds', folds, 'Seed', page.Seed.Value, 'Bins', settings.Bins, 'ComputeShap', page.ComputeShap.Value, ...
                    'Split', page.splitSpec(data));
                kind = page.Kind; trainer = page.App.Services.Trainer;
                services = struct('Trainer', @(x, y, condition, callback) trainer(kind, x, y, names, condition, period_options, callback), ...
                    'Predictor', page.App.Services.Predictor, 'Shap', page.App.Services.Shap);
                started = tic;
                dialog.Indeterminate = 'off'; dialog.Value = 0;
                dialog.Message = sprintf('学習を始めます（目的変数 %d列 × 条件 %d）。', numel(targets), numel(conditions));
                records = evaluate_modeling_batch(inputs, responses, names, targets, conditions, options, services, ...
                    @(event) page.reportProgress(dialog, event, started));
                AnalysisController.closeProgress(dialog);
                page.acceptRecords(records, data, period_options, toc(started));
                if ~isempty(missing_report)
                    info = missing_report.Properties.UserData;
                    page.message(sprintf('欠損値の扱い：%d 行を除き、%d 個の空欄を埋めて学習しました（使った行 %d）。', info.DroppedRows, ...
                        sum(missing_report.("処理した数")(missing_report.("扱い") ~= "drop")), info.RemainingRows));
                end
            catch err
                AnalysisController.closeProgress(dialog); page.showError(err);
            end
        end

        % ---------- ④ 結果 ----------
        function selectRow(page, row)
            if row < 1 || row > numel(page.Records), return; end
            page.SelectedRow = row; page.highlightSelectedRow(); page.showRecord(page.Records{row});
        end
        function computeShapForSelected(page)
            dialog = [];
            try
                [record, row] = page.selectedRecord();
                dialog = page.App.startProgress('SHAP 解析', 'SHAP値を計算しています。');
                limit = min(size(record.Inputs, 1), page.App.Constants.MAX_SHAP_POINTS);
                [explainer, values] = page.App.Services.Shap(record.Model, record.Inputs(1:limit, :));
                if ~isequal(size(values), [limit, size(record.Inputs, 2)]) || any(~isfinite(values(:)))
                    error('modeling:shapShape', 'SHAP値の形状または数値が不正です。');
                end
                record.Shap = struct('Explainer', explainer, 'Values', values, 'Inputs', record.Inputs(1:limit, :));
                record.ShapStatus = '成功';
                page.Records{row} = record; page.App.Models.setRecord(record.Id, record);
                AnalysisController.closeProgress(dialog);
                page.refreshModelTable(); page.selectRow(row); page.Result.showCharts();
                page.message(sprintf('SHAPを計算しました（先頭%d行）: %s', limit, page.recordLabel(record)));
            catch err
                AnalysisController.closeProgress(dialog); page.showError(err);
            end
        end
        function computeShapInteractionForSelected(page)
            % 選んだモデルの SHAP の2次の交互作用（Pro 版）。途中で止められる（行ごとに確かめる）。
            dialog = [];
            try
                require_pro_feature('SHAP の交互作用');
                [record, row] = page.selectedRecord();
                limit = min(size(record.Inputs, 1), page.SHAP_INTERACTION_ROWS);
                dialog = page.App.startProgress('SHAP の交互作用', '準備しています。', true);
                model = record.Model; predictor = @(x) page.App.Services.Predictor(model, x);
                background = record.Inputs;
                options = struct('MaxBackground', page.SHAP_INTERACTION_BACKGROUND, 'Seed', page.settings().Seed, ...
                    'Progress', AnalysisController.progressReporter(dialog, 'SHAP の交互作用の計算を中止しました。'));
                record.ShapInteraction = calc_shap_interactions(predictor, background, record.Inputs(1:limit, :), record.InputNames, options);
                page.Records{row} = record; page.App.Models.setRecord(record.Id, record);
                AnalysisController.closeProgress(dialog);
                page.selectRow(row);
                tabs = page.Result.ChartTabs.Children; match = tabs(strcmp({tabs.Title}, page.CHART_SHAP_INTERACTION));
                if ~isempty(match), page.Result.ChartTabs.SelectedTab = match(1); end
                page.message(sprintf('SHAP の交互作用を計算しました（先頭%d行・背景 %d行）: %s', limit, record.ShapInteraction.BackgroundRows, page.recordLabel(record)));
            catch err
                AnalysisController.closeProgress(dialog); page.showError(err);
            end
        end
        function showShapInteraction(page, record)
            % SHAP の交互作用：強さの行列（対角は主効果、ほかは交互作用の平均の大きさ）、上位の組の依存図、組ごと・行ごとの表。
            result = record.ShapInteraction; names = result.Names; M = numel(names); panel = page.Result;
            ax = panel.addAxes(page.CHART_SHAP_INTERACTION);
            imagesc(ax, result.MeanAbs); colorbar(ax); axis(ax, 'image');
            ax.XTick = 1:M; ax.YTick = 1:M; ax.XTickLabel = names; ax.YTickLabel = names; ax.TickLabelInterpreter = 'none'; ax.XTickLabelRotation = 30;
            for i = 1:M
                for j = 1:M
                    % 暗い色のマス（値が最大の半分未満）は白い文字にして読みやすくする（画面の色の設定で塗り替えない：keep-color）。
                    color = [0.1, 0.1, 0.1]; if result.MeanAbs(i, j) < 0.5 * max(result.MeanAbs(:)), color = [1, 1, 1]; end
                    text(ax, j, i, sprintf('%.3g', result.MeanAbs(i, j)), 'HorizontalAlignment', 'center', 'FontSize', 9, 'Color', color, 'Tag', 'keep-color');
                end
            end
            title(ax, sprintf('SHAP交互作用の強さ（平均|Φ|。対角は主効果、ほかは組の交互作用の半分。%d行）', size(result.Values, 1)));
            % 上位の組の依存図：横軸は1つ目の説明変数、縦軸は組の交互作用 2Φij、色は2つ目の説明変数。
            count = min(page.SHAP_INTERACTION_PAIR_CHARTS, height(result.Pairs));
            tab = panel.addChartTab(page.CHART_SHAP_INTERACTION_PAIRS); holder = uigridlayout(tab, [1, 1]); holder.Padding = [4, 4, 4, 4];
            container = uipanel(holder, 'BorderType', 'none'); plots = uigridlayout(container, [1, count]); plots.Padding = [0, 0, 0, 0];
            charts = {container}; chart_names = {page.CHART_SHAP_INTERACTION_PAIRS};
            for index = 1:count
                first = find(strcmp(names, result.Pairs.("説明変数1")(index))); second = find(strcmp(names, result.Pairs.("説明変数2")(index)));
                pair = 2 * result.Values(:, first, second);
                ax = uiaxes(plots); scatter(ax, result.Inputs(:, first), pair, 20, result.Inputs(:, second), 'filled');
                scale = colorbar(ax); scale.Label.String = names{second}; scale.Label.Interpreter = 'none';
                xlabel(ax, names{first}, 'Interpreter', 'none'); ylabel(ax, '交互作用 2Φ'); grid(ax, 'on');
                title(ax, sprintf('%s × %s', names{first}, names{second}), 'Interpreter', 'none');
                charts{end + 1} = ax; chart_names{end + 1} = sprintf('SHAP交互作用：%s × %s', names{first}, names{second}); %#ok<AGROW>
            end
            panel.registerCharts(charts, chart_names);
            panel.setTable(page.TABLE_SHAP_INTERACTION, result.Pairs);
            % 行ごとの表：主効果 Φii と、組の交互作用 2Φij（すべて足すと 予測 − 背景データの予測の平均）。
            columns = {}; labels = {};
            for i = 1:M, columns{end + 1} = result.Values(:, i, i); labels{end + 1} = ['主効果_' names{i}]; end %#ok<AGROW>
            for i = 1:M - 1
                for j = i + 1:M, columns{end + 1} = 2 * result.Values(:, i, j); labels{end + 1} = ['交互作用_' names{i} '_x_' names{j}]; end %#ok<AGROW>
            end
            rows_table = [table(result.Prediction, result.Base, 'VariableNames', {'予測', '背景データの予測の平均'}), ...
                array2table([columns{:}], 'VariableNames', matlab.lang.makeUniqueStrings(matlab.lang.makeValidName(labels)))];
            panel.setTable(page.TABLE_SHAP_INTERACTION_ROWS, rows_table);
        end
        function saveSelected(page)
            try
                record = page.selectedRecord();
                kind = page.Kind; if isa(record.Model, 'ProcessRegressionModel'), kind = 'regression'; end
                path = page.App.chooseSaveFile({'*.mat', '学習済みモデル（*.mat）'}, ['選択モデルを保存: ' record.Target], ...
                    default_model_filename(kind, record.Target, record.Condition));
                if isempty(path), return; end
                page.saveSelectedTo(path);
            catch err
                page.showError(err);
            end
        end
        function report = saveSelectedTo(page, path)
            % 選んだ1モデルだけを、再学習せずに保存して検証する。
            [record, row] = page.selectedRecord();
            if isa(record.Model, 'ProcessRegressionModel')
                report = save_regression_model(record.Model, path);
            else
                save_train_model(record.Model, path);
                expected = struct('KernelFunction', record.Condition.Kernel, 'FitMethod', record.Condition.FitMethod, ...
                    'BasisFunction', 'constant', 'NumObservations', size(record.Inputs, 1));
                report = verify_saved_model(path, record.Model, page.Kind, expected);
            end
            record.Verification = report.Checks; record.SavedPath = path;
            page.Records{row} = record; page.App.Models.setRecord(record.Id, record);
            page.Result.setTable(page.TABLE_VERIFICATION, report.Checks); page.Result.showTable(page.TABLE_VERIFICATION);
            page.refreshModelTable(); page.highlightSelectedRow(); page.App.applyTheme();
            [~, base, extension] = fileparts(path);
            entry = page.logEntry(record); entry.SavePath = path; entry.Verification = table2struct(report.Checks);
            entry.Status = 'saved'; if ~report.Success, entry.Status = 'verification_failed'; end
            page.App.logTraining(page, entry);
            if ~report.Success
                error('AnalysisApp:verificationFailed', '%s（%s）。「%s」の表で不一致の項目を確認してください。', ...
                    page.App.Constants.INVALID_MODEL_MESSAGE, [base extension], page.TABLE_VERIFICATION);
            end
            page.message(sprintf('保存して検証に成功しました: %s（%s）', [base extension], page.recordLabel(record)));
            notice = page.App.releaseNotice();
            if ~isempty(notice), page.message(notice); end
        end
        function exportOutput(page)
            try
                record = page.selectedRecord();
                default_name = sprintf('%s_%s_%s.csv', page.OUTPUT_FILE_PREFIX, matlab.lang.makeValidName(record.Target), ...
                    matlab.lang.makeValidName(modeling_condition_label(record.Condition)));
                path = page.App.chooseSaveFile({'*.csv', 'CSV'; '*.xlsx', 'Excel'}, '予測・SHAPの出力を保存', default_name);
                if isempty(path), return; end
                page.exportOutputTo(path);
            catch err
                page.showError(err);
            end
        end
        function exportOutputTo(page, path)
            record = page.selectedRecord();
            write_result_table(page.outputTable(record), path, record.Source);
            [~, base, extension] = fileparts(path);
            page.message(sprintf('予測・SHAPの出力を保存しました: %s（%s）', [base extension], page.recordLabel(record)));
            if isempty(record.Shap)
                page.message('このモデルはSHAPを計算していないため、SHAPの列はありません。「選択モデルのSHAPを計算」の後に保存すると含まれます。');
            elseif size(record.Shap.Values, 1) < numel(record.SourceRows)
                page.message(sprintf('SHAPは先頭%d行だけ計算しているため、それ以降の行のSHAPは空欄です。', size(record.Shap.Values, 1)));
            end
        end
        function exportModelList(page)
            try
                if isempty(page.Records), error('modeling:noRecord', '保存する一覧がありません。先に③で実行してください。'); end
                path = page.App.chooseSaveFile({'*.csv', 'CSV'; '*.xlsx', 'Excel'}, 'モデルの一覧を保存', 'model_list.csv');
                if isempty(path), return; end
                write_result_table(page.ModelTable.Data, path); page.message('モデルの一覧を保存しました。');
            catch err
                page.showError(err);
            end
        end
        function openSample(page)
            path = page.App.samplePath(page.SAMPLE_FILE);
            if isempty(path), return; end
            if ~isfile(path)
                page.showError(MException('modeling:noSample', 'サンプルファイルが見つかりません: %s', path)); return;
            end
            page.Source.open(path, page.SAMPLE_SHEETS.(page.Kind), 1);
        end
        function onSettingsChanged(page)
            page.FitInfo.Text = page.fitMethodText(); page.refreshPlan();
        end
    end

    methods (Access = private)
        % ================= 画面の作成 =================
        function buildDataStep(page)
            tab = uitab(page.Steps, 'Title', '① データを開く'); page.StepTabs.Data = tab;
            grid = uigridlayout(tab, [4, 1]); grid.RowHeight = {40, 70, '1x', 32};
            AppPage.hint(grid, ['学習に使う Excel（.xlsx）または CSV を開きます。1行目が列名でない場合は「ヘッダー行」を変更してください。' ...
                '数値の列だけを学習に使用でき、空欄を含む行があると確認時にお知らせします。']);
            page.Source = DataSourceControl(page, grid);
            % 読み込んだデータは、表で中身を確かめるタブと、グラフで傾向を確かめるタブに分けて表示する。
            page.DataTabs = uitabgroup(grid);
            table_tab = uitab(page.DataTabs, 'Title', 'データの表'); holder = uigridlayout(table_tab, [1, 1]); holder.Padding = [4, 4, 4, 4];
            page.Preview = uitable(holder, 'RowName', 'numbered');
            chart_tab = uitab(page.DataTabs, 'Title', 'グラフで傾向を見る');
            page.Explorer = DataExplorer(page, chart_tab, page.isPro());
            missing_tab = uitab(page.DataTabs, 'Title', '欠損値の扱い');
            page.MissingPanel = MissingValuePanel(missing_tab, page.isPro(), @() page.variablesChanged());
            page.Source.PreviewTable = page.Preview; page.Source.LoadedFcn = @(data) page.dataLoaded(data);
            row = uigridlayout(grid, [1, 3]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {'1x', 190, 220};
            uilabel(row, 'Text', sprintf('表は先頭%d行の表示です。学習には全行を使用します。「グラフで傾向を見る」で列の傾向を確認できます。', DataSourceControl.PREVIEW_ROWS));
            uibutton(row, 'Text', 'サンプルデータを開く', 'ButtonPushedFcn', @(~, ~) page.openSample(), ...
                'Tooltip', '合成データのサンプルを開いて操作を試せます（同梱していない版では、別に配ったブックを選びます）。');
            AppPage.primaryButton(row, '次へ：② 変数を選ぶ ▶', @(~, ~) page.goTo('Variables'));
        end
        function buildVariableStep(page)
            tab = uitab(page.Steps, 'Title', '② 変数を選ぶ'); page.StepTabs.Variables = tab;
            grid = uigridlayout(tab, [2, 2]); grid.RowHeight = {'1x', 36}; grid.ColumnWidth = {'1x', '1.6x'};
            left = AppPage.section(grid, '目的変数（予測したい列）');
            left_grid = uigridlayout(left, [2, 1]); left_grid.RowHeight = {62, '1x'};
            AppPage.hint(left_grid, sprintf(['複数選ぶと、列ごとに別のモデルを作ります（最大%d列）。' ...
                '複数選択は Ctrl キーを押しながらクリックします。'], page.App.Constants.MAX_TARGETS));
            page.Targets = uilistbox(left_grid, 'Items', {}, 'Value', {}, 'Multiselect', 'on', 'Enable', 'off', ...
                'ValueChangedFcn', @(~, ~) page.variablesChanged());
            right = AppPage.section(grid, '説明変数（モデルへの入力）');
            switch page.Kind
                case 'apc', right_grid = page.buildApcVariables(right);
                case 'swing', right_grid = page.buildSwingVariables(right);
                otherwise, right_grid = page.buildGenericVariables(right);
            end
            uilabel(right_grid, 'Text', 'モデルへ渡す順序（学習の前に確認してください）', 'FontWeight', 'bold');
            page.MappingTable = uitable(right_grid, 'Data', cell(0, 3), 'RowName', {}, ...
                'ColumnName', {'順序', 'モデルの変数名', '入力ファイルの列'}, 'ColumnWidth', {50, 'auto', 'auto'});
            if strcmp(page.Kind, 'generic')
                page.MappingTable.CellSelectionCallback = @(~, event) page.orderRowSelected(event);
                row = uigridlayout(right_grid, [1, 3]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {'1x', 90, 90};
                page.OrderInfo = uilabel(row, 'Text', '順序を変える場合は、上の表で行を選んでから移動します。');
                uibutton(row, 'Text', '▲ 上へ', 'ButtonPushedFcn', @(~, ~) page.moveOrder(-1));
                uibutton(row, 'Text', '▼ 下へ', 'ButtonPushedFcn', @(~, ~) page.moveOrder(1));
            end
            bottom = uigridlayout(grid, [1, 3]); bottom.Layout.Row = 2; bottom.Layout.Column = [1, 2];
            bottom.Padding = [0, 0, 0, 0]; bottom.ColumnWidth = {'1x', 240};
            page.SelectionState = AppPage.stateLabel(bottom);
            AppPage.primaryButton(bottom, '次へ：③ 条件を決めて実行 ▶', @(~, ~) page.goTo('Conditions'));
        end
        function pro = isPro(page)
            pro = strcmp(page.App.Edition, 'pro');
        end
        function grid = buildApcVariables(page, parent)
            grid = uigridlayout(parent, [4, 1]); grid.RowHeight = {44, 132, 22, '1x'};
            AppPage.hint(grid, ['APCモデルの4変数に、入力ファイルの列を割り当てます。列名が同じ場合は自動で選びます。' ...
                '保存するモデルの変数名と順序は固定です（制御側との互換のため）。']);
            holder = uigridlayout(grid, [1, 1]); holder.Padding = [0, 0, 0, 0];
            page.Mapper = ColumnMapper(holder); page.Mapper.ChangedFcn = @() page.variablesChanged();
        end
        function grid = buildSwingVariables(page, parent)
            grid = uigridlayout(parent, [6, 1]); grid.RowHeight = {30, 30, 22, 110, 22, '1x'};
            row = uigridlayout(grid, [1, 2]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {150, '1x'};
            uilabel(row, 'Text', 'モード');
            page.SwingMode = uidropdown(row, 'Items', {page.MODE_WITHOUT, page.MODE_WITH}, 'Value', page.MODE_WITHOUT, ...
                'ValueChangedFcn', @(~, ~) page.variablesChanged());
            row = uigridlayout(grid, [1, 2]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {150, '1x'};
            uilabel(row, 'Text', 'レジスト膜厚の列（nm）');
            page.ResistColumn = uidropdown(row, 'Items', {ColumnMapper.NONE}, 'Enable', 'off', ...
                'ValueChangedFcn', @(~, ~) page.variablesChanged());
            uilabel(grid, 'Text', '下地の説明変数（「下地あり」のとき選択。複数選択は Ctrl キーを押しながらクリック）');
            page.Underlayers = uilistbox(grid, 'Items', {}, 'Value', {}, 'Multiselect', 'on', 'Enable', 'off', ...
                'ValueChangedFcn', @(~, ~) page.variablesChanged());
        end
        function grid = buildGenericVariables(page, parent)
            heights = {44, 130, 22, '1x', 30};
            if page.isPro(), heights = {44, 110, 22, 64, 22, '1x', 30}; end
            grid = uigridlayout(parent, [numel(heights), 1]); grid.RowHeight = heights;
            AppPage.hint(grid, ['モデルの入力に使う列を選びます（複数選択は Ctrl キーを押しながらクリック）。' ...
                'GPRのMATは列名を持たないため、下の表の順序（1列目、2列目…）で入力と対応します。']);
            page.Predictors = uilistbox(grid, 'Items', {}, 'Value', {}, 'Multiselect', 'on', 'Enable', 'off', ...
                'ValueChangedFcn', @(~, ~) page.variablesChanged());
            if page.isPro()
                % Pro 版：選んだ説明変数のうち、ロット・装置名などの質的変数として扱う列（すべての回帰方式で使える）。
                uilabel(grid, 'Text', '質的変数として扱う列（Pro版。文字の列も選べます）', 'FontWeight', 'bold');
                page.Qualitative = uilistbox(grid, 'Items', {}, 'Value', {}, 'Multiselect', 'on', ...
                    'ValueChangedFcn', @(~, ~) page.variablesChanged(), ...
                    'Tooltip', ['選んだ列は値ごとのグループ（水準）として扱います。GPR は水準どうしの似かたを学習し、' ...
                    '重回帰・PLS はダミー変数、木の方式は水準の組で分け、CatBoost は並べた順の目的変数の平均（Ordered TS）に置き換えます。']);
            end
        end
        function buildConditionStep(page)
            tab = uitab(page.Steps, 'Title', '③ 条件を決めて実行'); page.StepTabs.Conditions = tab;
            with_hyper = strcmp(page.Kind, 'generic') && page.isPro();
            grid = uigridlayout(tab, [2, 2]); grid.RowHeight = {'1x', 44}; grid.ColumnWidth = {'1x', '1x'};
            if with_hyper, grid.RowHeight = {305, '1x', 44}; end
            left = AppPage.section(grid, 'モデルの条件'); page.buildModelConditions(left);
            page.buildEvaluationConditions(AppPage.section(grid, '評価とSHAPの条件'));
            if with_hyper
                % Pro 版の汎用回帰：木・ブースティング系の方式のハイパーパラメータを調整し、グリッド／ランダムサーチで探索する。
                % 左の「モデルの条件」は上下いっぱいに使い、右の評価の条件の下にハイパーパラメータを置く。
                left.Layout.Row = [1, 2];
                section = AppPage.section(grid, 'ハイパーパラメータ（Pro版）');
                section.Layout.Row = 2; section.Layout.Column = 2;
                page.Hyper = HyperparameterEditor(page, section); page.Hyper.ChangedFcn = @() page.conditionsChanged();
            end
            bottom = uigridlayout(grid, [1, 2]); bottom.Layout.Row = numel(grid.RowHeight); bottom.Layout.Column = [1, 2];
            bottom.Padding = [0, 0, 0, 0]; bottom.ColumnWidth = {'1x', 280};
            page.Plan = AppPage.stateLabel(bottom);
            page.RunButton = AppPage.primaryButton(bottom, 'モデリング・SHAP評価を実行', @(~, ~) page.runModeling());
        end
        function buildModelConditions(page, parent)
            settings = page.settings(); constants = page.App.Constants;
            kernels = constants.KERNELS; default_kernel = settings.Kernel;
            if strcmp(page.Kind, 'swing')
                default_kernel = settings.SwingKernel;
                % swingperiodic（周期カーネル）は Pro 版だけの選択肢。
                if page.isPro(), kernels = constants.SWING_KERNELS; end
            end
            % Pro 版の汎用回帰では、説明変数ごとの効果の和で表す加法カーネル（additive）も選べる。
            % additive2 は、加法カーネルに2つの説明変数の組の交互作用の項を足したもの（Pro 版）。
            if strcmp(page.Kind, 'generic') && page.isPro(), kernels = [kernels, {'additive', 'additive2'}]; end
            if ~any(strcmp(kernels, default_kernel)), default_kernel = constants.DEFAULT_KERNEL; end
            heights = {22, 190, 44};
            if strcmp(page.Kind, 'generic')
                % 通常版：GPR・重回帰・PLS・ランダムフォレスト・バギング木（木の本数を入力）。
                % Pro 版：さらに EBM・XGBoost・LightGBM・CatBoost。木の本数などは下の「ハイパーパラメータ」で調整する。
                layout = {'gpr', 'linear', 'pls'; 'forest', 'bagging', ''};
                if page.isPro(), layout = {'gpr', 'linear', 'pls'; 'forest', 'bagging', 'ebm'; 'xgboost', 'lightgbm', 'catboost'}; end
                % 通常版は PLS の成分数・木の本数・損失関数、Pro 版は PLS の成分数・損失関数・CatBoost の並べ替え列の3行。
                rows = size(layout, 1); extra = {30, 30, 30};
                heights = [{22}, repmat({26}, 1, rows), extra, {22, '1x', 44}];
            end
            grid = uigridlayout(parent, [numel(heights) + 1, 1]); grid.RowHeight = [heights, {'1x'}];
            % 汎用回帰ではカーネルの一覧を残りの高さいっぱいに広げるため、最後の空き行は使わない。
            if strcmp(page.Kind, 'generic'), grid.RowHeight{end} = 0; end
            if strcmp(page.Kind, 'generic')
                uilabel(grid, 'Text', '回帰方式（複数選ぶと比較します）', 'FontWeight', 'bold');
                for line = 1:rows
                    row = uigridlayout(grid, [1, 3]); row.Padding = [0, 0, 0, 0];
                    for column = 1:3
                        name = layout{line, column};
                        if isempty(name), uilabel(row, 'Text', ''); continue; end
                        page.Regressors.(name) = page.regressorBox(row, page.REGRESSOR_LABELS.(name), strcmp(name, 'gpr'));
                    end
                end
                row = uigridlayout(grid, [1, 3]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {150, 90, '1x'};
                [~, page.PlsComponents] = AppPage.numberField(row, 'PLSの成分数', 2, [1, 100], true);
                page.PlsComponents.Enable = 'off'; page.PlsComponents.ValueChangedFcn = @(~, ~) page.conditionsChanged();
                uilabel(row, 'Text', '（説明変数の数以下）');
                if ~page.isPro()
                    row = uigridlayout(grid, [1, 3]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {150, 90, '1x'};
                    limits = ProcessRegressionModel.TREE_LIMITS;
                    [~, page.TreeCount] = AppPage.numberField(row, '木の本数', ProcessRegressionModel.DEFAULT_TREES, limits, true);
                    page.TreeCount.Enable = 'off'; page.TreeCount.ValueChangedFcn = @(~, ~) page.conditionsChanged();
                    uilabel(row, 'Text', sprintf('（%d〜%d。2方式で共通）', limits(1), limits(2)), ...
                        'Tooltip', 'ランダムフォレスト・バギング木で共通の木の本数です。多いほど予測が安定し、学習に時間がかかります。');
                end
                page.buildLossRow(grid);
                if page.isPro(), page.buildCatBoostOrderRow(grid); end
            end
            uilabel(grid, 'Text', 'GPRのカーネル（複数選ぶと比較します。Ctrl キーを押しながら複数選択）', 'FontWeight', 'bold');
            page.Kernels = uilistbox(grid, 'Items', kernels, 'Value', {default_kernel}, 'Multiselect', 'on', ...
                'ValueChangedFcn', @(~, ~) page.conditionsChanged());
            page.FitInfo = AppPage.hint(grid, page.fitMethodText());
            if strcmp(page.Kind, 'swing') && page.isPro()
                AppPage.hint(grid, ['swingperiodic はレジスト膜厚の周期を持つ Swing Curve 専用カーネルです（Pro版）。' ...
                    '周期は右の「周期の探索範囲」の中から、当てはまり（周辺尤度）が最も良い値を自動で選びます。候補ごとに学習し直すため時間がかかります。']);
            else
                AppPage.fillLastRow(grid);
            end
        end
        function buildLossRow(page, grid)
            % GPR 以外の方式の損失関数。分位点を選ぶと、目的変数の τ 分位点（例：0.9 なら上側 10% の線）を予測する。
            row = uigridlayout(grid, [1, 4]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {150, '1x', 62, 126};
            uilabel(row, 'Text', '損失関数（GPR以外）', ...
                'Tooltip', ['二乗誤差は目的変数の平均を予測します。分位点（ピンボール損失）は τ 分位点を予測します' ...
                '（τ = 0.9 なら、実測の約9割がその値以下になる線）。GPR はこの設定によらず平均を予測します。']);
            page.LossChoice = uidropdown(row, 'Items', {page.LOSS_SQUARED, page.LOSS_QUANTILE}, 'Value', page.LOSS_SQUARED, ...
                'ValueChangedFcn', @(~, ~) page.conditionsChanged());
            limits = ProcessRegressionModel.QUANTILE_LIMITS;
            uilabel(row, 'Text', '分位点 τ');
            page.QuantileLevel = uieditfield(row, 'text', 'Value', quantile_level_text(page.DEFAULT_QUANTILE), ...
                'Enable', 'off', 'ValueChangedFcn', @(~, ~) page.conditionsChanged(), ...
                'Tooltip', sprintf('%g〜%g。複数の値はカンマか空白で区切ります（例：0.1, 0.5, 0.9）。', limits(1), limits(2)));
        end
        function buildCatBoostOrderRow(page, grid)
            % CatBoost の順序付きブースティングと、質的変数の Ordered Target Statistics で使う行の並べ方（Pro 版）。
            row = uigridlayout(grid, [1, 2]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {150, '1x'};
            uilabel(row, 'Text', 'CatBoost の並べ替え列');
            page.CatBoostOrder = uidropdown(row, 'Items', {page.ORDER_NONE}, 'Value', page.ORDER_NONE, 'Enable', 'off', ...
                'ValueChangedFcn', @(~, ~) page.conditionsChanged(), ...
                'Tooltip', ['CatBoost は行を並べ、各行の計算に「その行より前の行」だけを使います（質的変数の置き換えと、' ...
                'ハイパーパラメータで順序付きブースティングを1にしたときの勾配）。日時・処理順などの列を選ぶと、その値の小さい順に並べます。' ...
                '文字の列は文字の順に並べます。指定しないときは乱数の順です。説明変数に選んでいない列も選べます。']);
        end
        function buildEvaluationConditions(page, parent)
            heights = {60, 30, 30, 30, 30};
            % Pro 版：交差検証の分け方（ランダム／時系列）と時系列の順の列の2行。
            if page.isPro(), heights = [heights, {30, 30}]; end
            with_period = strcmp(page.Kind, 'swing') && page.isPro();
            if with_period, heights = [heights, {26, 30, 30, 26, 30, 30, 30}]; end
            grid = uigridlayout(parent, [numel(heights) + 1, 2]); grid.RowHeight = [heights, {'1x'}]; grid.ColumnWidth = {'1.3x', '1x'};
            label = AppPage.hint(grid, ['初期状態では交差検証を使わず、学習に使ったデータでの当てはまり（RMSE・R²）で評価します。' ...
                '未知のデータに近い精度で比べたいときは、下のチェックを入れて交差検証（学習に使っていない行での予測）で評価します。']);
            label.Layout.Column = [1, 2];
            page.UseCrossValidation = uicheckbox(grid, 'Text', '交差検証で評価する（学習の回数が「分割数＋1」倍になります）', 'Value', false);
            page.UseCrossValidation.Layout.Column = [1, 2];
            [~, page.Folds] = AppPage.numberField(grid, '交差検証の分割数（2〜10）', page.DEFAULT_FOLDS, [2, 10], true);
            [~, page.Seed] = AppPage.numberField(grid, '分割の乱数seed', 0, [0, 2^32 - 1], true);
            if page.isPro()
                uilabel(grid, 'Text', '交差検証の分け方（Pro版）');
                page.SplitMode = uidropdown(grid, 'Items', {page.SPLIT_RANDOM, page.SPLIT_TIME}, 'Value', page.SPLIT_RANDOM, ...
                    'Tooltip', ['時系列：行を時系列の順に並べて「分割数＋1」個の区間に分け、前の区間までで学習して次の区間を予測します' ...
                    '（未来の行を学習に使わない）。最初の区間の行は評価しません。ハイパーパラメータの探索も同じ分け方で比べます。']);
                uilabel(grid, 'Text', '時系列の順の列');
                page.SplitOrder = uidropdown(grid, 'Items', {page.TIME_BY_ROWS}, 'Value', page.TIME_BY_ROWS, ...
                    'Tooltip', '日時・処理順などの列の小さい順に並べます（文字の列は文字の順）。指定しないときは、ファイルの行の順です。');
            end
            page.ComputeShap = uicheckbox(grid, 'Text', sprintf('SHAPも計算する（先頭最大%d行。後から計算もできます）', page.App.Constants.MAX_SHAP_POINTS), ...
                'Value', page.settings().ShowPlots);
            page.ComputeShap.Layout.Column = [1, 2];
            fields = {page.Folds, page.Seed, page.UseCrossValidation, page.ComputeShap};
            if page.isPro(), fields = [fields, {page.SplitMode, page.SplitOrder}]; end
            for index = 1:numel(fields), fields{index}.ValueChangedFcn = @(~, ~) page.conditionsChanged(); end
            % 周期の探索範囲は Pro 版だけ（swingperiodic と SHAP のカーブ評価で使う）。
            if with_period, page.buildPeriodOptions(grid); end
            AppPage.fillLastRow(grid);
        end
        function buildPeriodOptions(page, grid)
            defaults = swing_period_options();
            label = uilabel(grid, 'Text', '周期の探索範囲（swingperiodic と SHAP のカーブ評価で使用）', 'FontWeight', 'bold');
            label.Layout.Column = [1, 2];
            [~, page.Period.Wavelength] = AppPage.numberField(grid, '露光波長（nm）', defaults.Wavelength, [eps, Inf], false);
            [~, page.Period.RefractiveIndex] = AppPage.numberField(grid, 'レジスト屈折率', defaults.RefractiveIndex, [eps, Inf], false);
            page.Period.Reference = uilabel(grid, 'Text', '', 'Interpreter', 'none'); page.Period.Reference.Layout.Column = [1, 2];
            page.Period.Custom = uicheckbox(grid, 'Text', '探索範囲を自分で指定する（未指定は基準周期の75〜125%）', 'Value', false);
            page.Period.Custom.Layout.Column = [1, 2];
            [~, page.Period.Lower] = AppPage.numberField(grid, '周期の下限（nm）', defaults.PeriodBounds(1), [eps, Inf], false);
            [~, page.Period.Upper] = AppPage.numberField(grid, '周期の上限（nm）', defaults.PeriodBounds(2), [eps, Inf], false);
            names = {'Wavelength', 'RefractiveIndex', 'Custom', 'Lower', 'Upper'};
            for index = 1:numel(names), page.Period.(names{index}).ValueChangedFcn = @(~, ~) page.periodChanged(); end
            page.periodChanged();
        end
        function buildResultStep(page)
            tab = uitab(page.Steps, 'Title', '④ 結果を比べて保存'); page.StepTabs.Results = tab;
            grid = uigridlayout(tab, [4, 1]); grid.RowHeight = {22, page.MODEL_TABLE_HEIGHT, 34, '1x'}; page.ResultGrid = grid;
            uilabel(grid, 'Text', '学習したモデルの一覧（行をクリックすると、下に評価とグラフを表示します。以前の実行結果も残ります。比較は同じ目的変数・同じ評価データの中で行います）', 'FontWeight', 'bold');
            page.ModelTable = uitable(grid, 'Data', table(), 'RowName', {}, 'CellSelectionCallback', @(~, event) page.modelRowSelected(event));
            % Pro 版は「SHAP交互作用」のボタンの分だけ、ボタンの列を1つ増やす。
            widths = {150, '1x', '1x', '1x', '1.2x', 100};
            if page.isPro(), widths = {150, '1x', '1x', '1x', '1x', '1.2x', 100}; end
            row = uigridlayout(grid, [1, numel(widths)]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = widths;
            page.ExpandButton = uibutton(row, 'state', 'Text', 'グラフを大きく表示', 'ValueChangedFcn', @(~, ~) page.toggleExpand(), ...
                'Tooltip', 'モデルの一覧をたたみ、評価とグラフの表示を広げます。もう一度押すと戻ります。');
            AppPage.primaryButton(row, '選択モデルをMAT保存', @(~, ~) page.saveSelected());
            uibutton(row, 'Text', '選択モデルのSHAPを計算', 'ButtonPushedFcn', @(~, ~) page.computeShapForSelected(), ...
                'Tooltip', 'SHAPをまだ計算していないモデル、または失敗したモデルで計算し直します。MAT保存は不要です。');
            if page.isPro()
                uibutton(row, 'Text', 'SHAP交互作用（Pro版）', 'ButtonPushedFcn', @(~, ~) page.computeShapInteractionForSelected(), ...
                    'Tooltip', sprintf(['選んだモデルで、SHAP の2次の交互作用（2つの説明変数の組み合わせの効果）を求めます。' ...
                    '説明変数は%d個まで、先頭%d行、背景データは学習データから%d行です。'], page.SHAP_INTERACTION_MAX_FEATURES, ...
                    page.SHAP_INTERACTION_ROWS, page.SHAP_INTERACTION_BACKGROUND));
            end
            uibutton(row, 'Text', '予測・SHAPを1ファイルに保存', 'ButtonPushedFcn', @(~, ~) page.exportOutput(), ...
                'Tooltip', '選んだモデルについて、元データの説明変数・目的変数と、予測値・残差・SHAP値を並べた1つの表を CSV / Excel で保存します。');
            uibutton(row, 'Text', '一覧を保存', 'ButtonPushedFcn', @(~, ~) page.exportModelList());
            holder = uigridlayout(grid, [1, 1]); holder.Padding = [0, 0, 0, 0];
            page.Result = ResultPanel(page, holder, '①〜③を進めて実行すると、ここにモデルの評価とグラフを表示します。');
        end

        % ================= ① データ =================
        function dataLoaded(page, data)
            headers = data.Headers;
            selected = intersect(cellstr(string(page.Targets.Value)), headers, 'stable');
            if isempty(selected)
                % 判別できないときは選択しない（最終列などを勝手に目的変数にしない）。
                candidates = headers(ismember(lower(string(headers)), page.DEFAULT_TARGET_NAMES));
                if ~isempty(candidates), selected = candidates(1); end
            end
            set(page.Targets, 'Items', headers, 'Value', selected, 'Enable', 'on');
            switch page.Kind
                case 'apc'
                    page.Mapper.setRoles(page.App.Constants.PREDICTOR_NAMES, headers);
                case 'swing'
                    resist = ColumnMapper.NONE; match = find(strcmpi(headers, 'RESIST_TH'), 1);
                    if any(strcmp(headers, page.ResistColumn.Value)), resist = page.ResistColumn.Value;
                    elseif ~isempty(match), resist = headers{match}; end
                    set(page.ResistColumn, 'Items', [{ColumnMapper.NONE}, headers], 'Value', resist, 'Enable', 'on');
                    layers = intersect(cellstr(string(page.Underlayers.Value)), headers, 'stable');
                    if isempty(layers), layers = headers(ismember(headers, page.App.Constants.PREDICTOR_NAMES(1:3))); end
                    set(page.Underlayers, 'Items', headers, 'Value', layers);
                otherwise
                    kept = intersect(cellstr(string(page.Predictors.Value)), headers, 'stable');
                    set(page.Predictors, 'Items', headers, 'Value', kept, 'Enable', 'on');
                    page.Order = page.Order(ismember(page.Order, kept));
            end
            if ~isempty(page.CatBoostOrder)
                order = page.ORDER_NONE; if any(strcmp(headers, page.CatBoostOrder.Value)), order = page.CatBoostOrder.Value; end
                page.CatBoostOrder.Items = [{page.ORDER_NONE}, headers(:)']; page.CatBoostOrder.Value = order;
                page.conditionsChanged();
            end
            page.MissingPanel.setData(data);
            if ~isempty(page.SplitOrder)
                order = page.TIME_BY_ROWS; if any(strcmp(headers, page.SplitOrder.Value)), order = page.SplitOrder.Value; end
                page.SplitOrder.Items = [{page.TIME_BY_ROWS}, headers(:)']; page.SplitOrder.Value = order;
            end
            page.variablesChanged(); page.Explorer.setData(data);
            page.message(sprintf('%s を読み込みました（%d行）。次に「② 変数を選ぶ」で目的変数と説明変数を選びます。', ...
                page.Source.fileName(), size(data.Cells, 1)));
        end
        function [data, report] = workingData(page)
            % 学習に使うデータ：開いたデータに、①の「欠損値の扱い」（行を除く・埋める）を当てたもの。
            [data, report] = page.MissingPanel.apply(page.Source.Data);
        end
        function count = workingRowCount(page)
            % 状況の表示用の行数（扱いが処理できないときは、開いたデータの行数）。
            try
                data = page.workingData(); count = size(data.Cells, 1);
            catch
                count = size(page.Source.Data.Cells, 1);
            end
        end
        function goTo(page, step)
            page.Steps.SelectedTab = page.StepTabs.(step);
        end

        % ================= ② 変数 =================
        function variablesChanged(page)
            if strcmp(page.Kind, 'swing')
                with_base = strcmp(page.SwingMode.Value, page.MODE_WITH) && ~isempty(page.Source.Data);
                page.Underlayers.Enable = matlab.lang.OnOffSwitchState(with_base);
            end
            if strcmp(page.Kind, 'generic'), page.updateOrder(); end
            page.MappingTable.Data = page.currentMapping();
            page.updateSelectionState(); page.refreshPlan();
        end
        function mapping = currentMapping(page)
            % {順序, モデルの変数名, 入力ファイルの列} の表を作る。
            mapping = cell(0, 3);
            if isempty(page.Source.Data), return; end
            switch page.Kind
                case 'apc'
                    mapping = page.Mapper.mapping();
                case 'swing'
                    columns = {}; names = {};
                    if strcmp(page.SwingMode.Value, page.MODE_WITH)
                        columns = cellstr(string(page.Underlayers.Value)); columns = columns(:)';
                        columns(strcmp(columns, page.ResistColumn.Value)) = [];
                        % 膜厚の変数名 RESIST_TH と重ならない、有効な変数名にする。
                        names = matlab.lang.makeUniqueStrings(matlab.lang.makeValidName(columns), {'RESIST_TH'});
                    end
                    columns{end + 1} = page.ResistColumn.Value; names{end + 1} = 'RESIST_TH';
                    mapping = [num2cell((1:numel(columns))'), names(:), columns(:)];
                otherwise
                    mapping = [num2cell((1:numel(page.Order))'), page.Order(:), page.Order(:)];
            end
        end
        function updateOrder(page)
            % 既に選んだ列の順序は保ち、新しく選んだ列を後ろへ加える。
            selected = cellstr(string(page.Predictors.Value)); selected = selected(:)';
            kept = page.Order(ismember(page.Order, selected));
            page.Order = [kept, selected(~ismember(selected, kept))];
            if ~isempty(page.Qualitative)
                set(page.Qualitative, 'Items', page.Order, 'Value', intersect(cellstr(string(page.Qualitative.Value)), page.Order, 'stable'));
            end
            page.SelectedOrderRow = min(page.SelectedOrderRow, numel(page.Order));
            page.updateOrderInfo();
        end
        function orderRowSelected(page, event)
            if isempty(event.Indices), return; end
            page.SelectedOrderRow = event.Indices(1, 1); page.updateOrderInfo();
        end
        function moveOrder(page, step)
            if page.SelectedOrderRow < 1
                page.message('順序を変える行を、上の表でクリックして選んでください。'); return;
            end
            page.movePredictor(page.SelectedOrderRow, step);
        end
        function updateOrderInfo(page)
            if isempty(page.OrderInfo), return; end
            if page.SelectedOrderRow >= 1 && page.SelectedOrderRow <= numel(page.Order)
                page.OrderInfo.Text = sprintf('移動する行: %d. %s', page.SelectedOrderRow, page.Order{page.SelectedOrderRow});
            else
                page.OrderInfo.Text = '順序を変える場合は、上の表で行を選んでから移動します。';
            end
        end
        function validateVariables(page)
            data = page.workingData(); constants = page.App.Constants;
            if isempty(data), page.goTo('Data'); error('modeling:noData', '「① データを開く」で入力ファイルを開いてください。'); end
            targets = cellstr(string(page.Targets.Value));
            if isempty(targets), error('modeling:targets', '目的変数（予測したい列）を左の一覧から選んでください。'); end
            mapping = page.currentMapping();
            if isempty(mapping), error('modeling:predictors', '説明変数を選んでください。'); end
            unassigned = strcmp(mapping(:, 3), ColumnMapper.NONE);
            if any(unassigned), error('modeling:predictors', '入力列を選んでいない説明変数があります: %s', strjoin(mapping(unassigned, 2), ', ')); end
            if strcmp(page.Kind, 'swing') && strcmp(page.SwingMode.Value, page.MODE_WITH) && size(mapping, 1) < 2
                error('modeling:underlayers', '「下地あり」では、膜厚以外の説明変数を1列以上選んでください。膜厚だけで学習する場合は「下地なし」を選びます。');
            end
            inputs = modeling_input_data(data, mapping, targets, page.qualitativeColumns());
            if strcmp(page.Kind, 'apc') && size(inputs, 1) < constants.MIN_TRAIN_ROWS
                error('modeling:tooFewRows', 'APC学習には%d行以上のデータが必要です（現在 %d行）。', constants.MIN_TRAIN_ROWS, size(inputs, 1));
            end
        end
        function updateSelectionState(page)
            % 確認ボタンはない。いまの選択を表示し、列の中身は実行時に自動で確認する。
            if isempty(page.Source.Data)
                page.setState(page.SelectionState, '先に「① データを開く」でファイルを開いてください。', false); return;
            end
            targets = numel(page.Targets.Value); mapping = page.MappingTable.Data;
            assigned = 0; if ~isempty(mapping), assigned = sum(~strcmp(mapping(:, 3), ColumnMapper.NONE)); end
            if targets == 0 || assigned == 0
                page.setState(page.SelectionState, '目的変数と説明変数を選んでください。', false);
            else
                page.setState(page.SelectionState, sprintf(['選択中：目的変数 %d列 / 説明変数 %d列 / %d行。' ...
                    '列の中身（数値・空欄・重複）は実行時に自動で確認します。'], targets, assigned, page.workingRowCount()), true);
            end
        end

        % ================= ③ 条件 =================
        function conditionsChanged(page)
            if isempty(page.UseCrossValidation), return; end
            % 分割数と乱数seedは、交差検証で評価するときと、ハイパーパラメータを探索するときに使う。
            enabled = matlab.lang.OnOffSwitchState(page.UseCrossValidation.Value || page.isSearching());
            page.Folds.Enable = enabled; page.Seed.Enable = enabled;
            if ~isempty(page.SplitMode)
                page.SplitMode.Enable = enabled;
                page.SplitOrder.Enable = matlab.lang.OnOffSwitchState(logical(enabled) && strcmp(page.SplitMode.Value, page.SPLIT_TIME));
                % 時系列の分け方は乱数を使わない。
                if strcmp(page.SplitMode.Value, page.SPLIT_TIME), page.Seed.Enable = 'off'; end
            end
            if strcmp(page.Kind, 'generic')
                page.PlsComponents.Enable = matlab.lang.OnOffSwitchState(page.Regressors.pls.Value);
                if ~isempty(page.TreeCount)
                    page.TreeCount.Enable = matlab.lang.OnOffSwitchState(page.Regressors.forest.Value || page.Regressors.bagging.Value);
                end
                page.Kernels.Enable = matlab.lang.OnOffSwitchState(page.Regressors.gpr.Value);
                page.QuantileLevel.Enable = matlab.lang.OnOffSwitchState(page.usesQuantileLoss(page.selectedRegressors()));
                if ~isempty(page.CatBoostOrder)
                    page.CatBoostOrder.Enable = matlab.lang.OnOffSwitchState(page.Regressors.catboost.Value && ~isempty(page.Source.Data));
                end
            end
            page.refreshPlan();
        end
        function searching = isSearching(page)
            searching = ~isempty(page.Hyper) && ~strcmp(page.Hyper.mode(), 'none');
        end
        function periodChanged(page)
            % 表示も学習と同じ swing_period_options で求める（式を1か所にまとめる）。
            defaults = swing_period_options(page.Period.Wavelength.Value, page.Period.RefractiveIndex.Value);
            page.Period.Reference.Text = sprintf('基準周期 = 波長 ÷ 屈折率 ÷ 2 = %.4f nm（探索範囲の既定 %.2f〜%.2f nm）', ...
                defaults.ReferencePeriod, defaults.PeriodBounds(1), defaults.PeriodBounds(2));
            enabled = matlab.lang.OnOffSwitchState(page.Period.Custom.Value);
            page.Period.Lower.Enable = enabled; page.Period.Upper.Enable = enabled;
        end
        function options = periodOptions(page)
            options = swing_period_options();
            if ~strcmp(page.Kind, 'swing') || ~page.isPro(), return; end
            bounds = [];
            if page.Period.Custom.Value, bounds = [page.Period.Lower.Value, page.Period.Upper.Value]; end
            options = swing_period_options(page.Period.Wavelength.Value, page.Period.RefractiveIndex.Value, bounds);
        end
        function regressors = selectedRegressors(page)
            regressors = {'gpr'};
            if ~strcmp(page.Kind, 'generic'), return; end
            names = [{'gpr'}, ProcessRegressionModel.METHODS];
            names = names(cellfun(@(name) isfield(page.Regressors, name), names));
            regressors = names(cellfun(@(name) page.Regressors.(name).Value, names));
        end
        function columns = qualitativeColumns(page)
            % 質的変数として扱う入力列（選んだ説明変数の中だけ）。Pro 版の汎用回帰以外は空。
            columns = {};
            if isempty(page.Qualitative), return; end
            columns = intersect(cellstr(string(page.Qualitative.Value)), page.Order, 'stable');
        end
        function conditions = conditions(page, predictor_count, levels)
            if nargin < 3, levels = cell(1, predictor_count); end
            regressors = page.selectedRegressors();
            if isempty(regressors), error('modeling:regressors', '回帰方式を1つ以上選んでください。'); end
            kernels = cellstr(string(page.Kernels.Value));
            if any(strcmp(regressors, 'gpr')) && isempty(kernels), error('modeling:kernels', 'GPRのカーネルを1つ以上選んでください。'); end
            if ~page.isPro() && any(strcmpi(kernels, 'swingperiodic'))
                error('modeling:proOnly', 'swingperiodic は Pro 版だけで使えるカーネルです。');
            end
            components = 2; trees = ProcessRegressionModel.DEFAULT_TREES; parameters = struct(); search = [];
            if strcmp(page.Kind, 'generic')
                components = page.PlsComponents.Value;
                if ~isempty(page.TreeCount), trees = page.TreeCount.Value; end
                if any(strcmp(regressors, 'pls')) && components > predictor_count
                    error('modeling:components', 'PLSの成分数（%d）は説明変数の数（%d）以下にしてください。', components, predictor_count);
                end
                if ~isempty(page.Hyper)
                    tunable = intersect(regressors, ProcessRegressionModel.TUNABLE_METHODS, 'stable');
                    for index = 1:numel(tunable), parameters.(tunable{index}) = page.Hyper.parameters(tunable{index}); end
                    search = page.Hyper.searchSpec(page.Folds.Value, page.Seed.Value);
                end
            end
            categorical = [];
            mapping = page.currentMapping(); mask = false(1, size(mapping, 1));
            if ~isempty(mapping), mask = ismember(mapping(:, 3)', page.qualitativeColumns()); end
            if any(mask), categorical = struct('Mask', mask, 'Levels', {levels}); end
            if ~page.isPro() && any(ismember(kernels, {'additive', 'additive2'})), error('modeling:proOnly', '加法カーネルは Pro 版だけで使えます。'); end
            extra = struct();
            if strcmp(page.Kind, 'generic')
                extra.Loss = struct('Type', 'squared', 'Quantile', NaN);
                if page.usesQuantileLoss(regressors)
                    extra.Loss = struct('Type', 'quantile', 'Quantile', parse_quantile_levels(page.QuantileLevel.Value));
                end
                if any(strcmp(regressors, 'catboost')), extra.Order = page.catBoostOrderValues(); end
                % 時系列の交差検証では、ハイパーパラメータの探索も同じ分け方で比べる。
                if page.isTimeSplit(), extra.SplitOrder = page.timeOrderValues(page.workingData()); end
            end
            conditions = modeling_conditions(kernels(:)', regressors, page.settings().FitMethod, components, trees, parameters, search, categorical, extra);
        end
        function split = splitSpec(page, data)
            % 交差検証の分け方（Pro 版の時系列）。時系列の順の値は、学習に使うデータの行ごと。
            split = struct('Mode', 'random', 'Order', []);
            if ~page.isTimeSplit(), return; end
            split.Mode = 'time'; split.Order = page.timeOrderValues(data);
        end
        function time = isTimeSplit(page)
            time = ~isempty(page.SplitMode) && strcmp(page.SplitMode.Value, page.SPLIT_TIME);
        end
        function values = timeOrderValues(page, data)
            rows = size(data.Cells, 1);
            if strcmp(page.SplitOrder.Value, page.TIME_BY_ROWS), values = (1:rows)'; return; end
            values = order_column_values(data, page.SplitOrder.Value);
        end
        function values = catBoostOrderValues(page)
            % CatBoost の並べ替え列の値（行ごと）。数値の列はその値、文字の列は文字の順の番号。指定がなければ空（乱数の順）。
            values = [];
            if isempty(page.CatBoostOrder) || strcmp(page.CatBoostOrder.Value, page.ORDER_NONE), return; end
            values = order_column_values(page.workingData(), page.CatBoostOrder.Value);
        end
        function count = conditionCount(page)
            regressors = page.selectedRegressors();
            count = nnz(~strcmp(regressors, 'gpr'));
            if page.usesQuantileLoss(regressors)
                count = count * numel(parse_quantile_levels(page.QuantileLevel.Value));
            end
            if any(strcmp(regressors, 'gpr')), count = count + numel(page.Kernels.Value); end
        end
        function result = usesQuantileLoss(page, regressors)
            result = ~isempty(page.LossChoice) && strcmp(page.LossChoice.Value, page.LOSS_QUANTILE) && any(~strcmp(regressors, 'gpr'));
        end
        function folds = validationFolds(page, ~)
            % 交差検証は利用者が選んだときだけ使う（条件の数によらない）。
            folds = 0;
            if page.UseCrossValidation.Value, folds = page.Folds.Value; end
        end
        function checkRowCount(page, rows, folds)
            % 交差検証では各分割の学習行が減るため、APCの最少行数を先に確認する。
            if folds < 2 || ~strcmp(page.Kind, 'apc'), return; end
            minimum = page.App.Constants.MIN_TRAIN_ROWS; training_rows = rows - ceil(rows / folds);
            % 時系列の交差検証では、最初の分割の学習は最初の区間（行数 ÷（分割数＋1））だけ。
            if page.isTimeSplit(), training_rows = floor(rows / (folds + 1)); end
            if training_rows < minimum
                error('modeling:foldRows', ['APCは各分割の学習に%d行以上必要です（現在は %d行）。' ...
                    '分割数を増やすか、交差検証を使わずに評価してください。'], minimum, training_rows);
            end
        end
        function box = regressorBox(page, parent, text, value)
            box = uicheckbox(parent, 'Text', text, 'Value', value, 'ValueChangedFcn', @(~, ~) page.conditionsChanged());
        end
        function text = fitMethodText(page)
            text = sprintf('GPRの Fit method: %s（変更は「%s」で行います。全GPR共通）', page.settings().FitMethod, AnalysisController.settingsTitle(page.App.Edition));
        end
        function refreshPlan(page)
            if isempty(page.Plan), return; end
            targets = numel(page.Targets.Value);
            if isempty(page.Source.Data) || targets == 0
                page.setState(page.Plan, '「① データを開く」「② 変数を選ぶ」を済ませると実行できます。', false); return;
            end
            try
                count = page.conditionCount();
            catch err
                page.setState(page.Plan, err.message, false); return;
            end
            folds = page.validationFolds(count);
            evaluation = '交差検証は使わず、学習データでの当てはまりで評価';
            if folds >= 2, evaluation = sprintf('%d分割の交差検証で評価', folds); end
            if folds >= 2 && page.isTimeSplit(), evaluation = sprintf('時系列の%d分割交差検証（前の行で学習し後の行で評価）で評価', folds); end
            shap = 'SHAPは計算しない'; if page.ComputeShap.Value, shap = 'SHAPも計算'; end
            search = '';
            if page.isSearching()
                trials = cellfun(@(name) page.Hyper.trialCount(name), intersect(page.selectedRegressors(), ProcessRegressionModel.TUNABLE_METHODS));
                if any(trials > 0)
                    combinations = sum(trials);
                    if page.usesQuantileLoss(page.selectedRegressors())
                        combinations = combinations * numel(parse_quantile_levels(page.QuantileLevel.Value));
                    end
                    search = sprintf(' ハイパーパラメータは合計%d通りを%d分割の交差検証で探索します（時間がかかります）。', combinations, page.Folds.Value);
                end
            end
            page.setState(page.Plan, sprintf('目的変数 %d列 × 条件 %d = %d モデルを学習します。%s、%s。%s', ...
                targets, count, targets * count, evaluation, shap, search), true);
        end
        function reportProgress(~, dialog, event, started)
            [fraction, summary] = format_progress(event.Done, event.Total, toc(started));
            dialog.Indeterminate = 'off'; dialog.Value = fraction;
            where = sprintf('目的変数 %s（%d / %d）', event.Target, event.TargetIndex, event.Targets);
            if event.Condition > 0
                where = sprintf('%s・条件 %d / %d', where, event.Condition, event.Conditions);
            end
            dialog.Message = sprintf('%s\n%s：%s', summary, where, event.Stage);
            drawnow;
            if dialog.CancelRequested
                error('AnalysisApp:cancelled', 'モデリングを中止しました。今回の結果は一覧へ追加していません。以前の結果は残っています。');
            end
        end

        % ================= ④ 結果 =================
        function toggleExpand(page)
            % 一覧をたたんで、グラフ（特にPro版のカーブ評価）を広く表示する。
            if page.ExpandButton.Value
                page.ResultGrid.RowHeight{1} = 0; page.ResultGrid.RowHeight{2} = 0; page.ExpandButton.Text = '一覧を表示する';
            else
                page.ResultGrid.RowHeight{1} = 22; page.ResultGrid.RowHeight{2} = page.MODEL_TABLE_HEIGHT; page.ExpandButton.Text = 'グラフを大きく表示';
            end
        end
        function acceptRecords(page, records, data, period_options, seconds)
            page.RunSequence = page.RunSequence + 1; first_row = numel(page.Records) + 1; succeeded = 0;
            for index = 1:numel(records)
                record = records{index};
                record.Id = 0; record.Run = page.RunSequence; record.Kind = page.Kind; record.Source = data;
                record.SourceRows = data.RowNumbers; record.Bins = page.settings().Bins; record.PeriodOptions = period_options;
                record.Mode = ''; if strcmp(page.Kind, 'swing'), record.Mode = page.SwingMode.Value; end
                record.Columns = page.MappingTable.Data(:, 3)'; record.Verification = table(); record.SavedPath = '';
                if ~isempty(record.Model)
                    record.Id = page.App.Models.count() + 1; succeeded = succeeded + 1;
                    page.App.Models.add(record.Model, page.recordLabel(record), page.Kind, record);
                end
                page.Records{end + 1} = record;
                entry = page.logEntry(record); entry.Status = 'evaluated'; if isempty(record.Model), entry.Status = 'failed'; end
                page.App.logTraining(page, entry);
            end
            page.refreshModelTable(); page.goTo('Results');
            page.selectRow(page.bestRow(first_row));
            page.message(sprintf('実行%d：%d モデル中 %d モデルの学習に成功しました（%.1f秒）。一覧から選んで比較し、採用するモデルを保存します。', ...
                page.RunSequence, numel(records), succeeded, seconds));
            failed = numel(records) - succeeded;
            if failed > 0, page.message(sprintf('%d モデルは学習に失敗しました。一覧の「備考」で理由を確認してください。', failed)); end
            page.showWarnings(page.runWarnings(records));
        end
        function warnings = runWarnings(page, records)
            % 学習時の注意（行数が少ない、SHAPの件数制限・失敗など）は、ダイアログと状況欄の両方へ残す。
            % 同じ注意が複数のモデルで出た場合は、1つにまとめて対象のモデル数を示す。
            notes = strings(0, 1); limit = page.App.Constants.MAX_SHAP_POINTS;
            for index = 1:numel(records)
                record = records{index};
                if ~isempty(record.Model) && ~isempty(strtrim(record.Note)), notes(end + 1, 1) = string(strtrim(record.Note)); end %#ok<AGROW>
            end
            [warnings, ~, group] = unique(notes, 'stable');
            for index = 1:numel(warnings)
                count = sum(group == index);
                if count > 1, warnings(index) = sprintf('%s（%dモデル）', warnings(index), count); end
            end
            if page.ComputeShap.Value && ~isempty(records) && size(records{1}.Inputs, 1) > limit
                warnings(end + 1, 1) = sprintf('SHAPは先頭%d行で計算しました。評価指標は全行で計算しています。', limit);
            end
        end
        function row = bestRow(page, first_row)
            % 今回の実行の最初の目的変数で、順位が1位のモデルを最初に表示する（model_rank_scores）。
            % 平均を予測するモデルと分位点のモデルは別々に順位を付けるため、平均のモデルがあればその1位を選ぶ。
            row = first_row; [ranks, ~, groups] = model_rank_scores(page.Records);
            target = page.Records{first_row}.Target; chosen = [];
            for index = first_row:numel(page.Records)
                if ranks(index) ~= 1 || ~strcmp(page.Records{index}.Target, target), continue; end
                if endsWith(groups(index), "/平均"), row = index; return; end
                if isempty(chosen), chosen = index; end
            end
            if ~isempty(chosen), row = chosen; end
        end
        function entry = logEntry(page, record)
            entry = struct('Function', page.Kind, 'InputFile', page.fileNameOf(record.Source), 'Rows', size(record.Inputs, 1), ...
                'Kernel', modeling_condition_label(record.Condition), 'FitMethod', record.Condition.FitMethod, ...
                'ElapsedSeconds', record.Seconds, 'Seed', page.Seed.Value);
            entry.Folds = 0; if ~isempty(record.FoldId), entry.Folds = max(record.FoldId); end
            if ~isempty(record.Model)
                entry.PredictorNames = record.Model.PredictorNames; entry.ResponseName = record.Model.ResponseName;
            end
        end
        function refreshModelTable(page)
            % 目的変数ごとにまとめ、その中は実行の順、同じ実行の中は精度の順位（平均は RMSE、分位点はピンボール損失の小さい順。失敗は最後）で並べる。
            % 分位点回帰のモデルは、評価データで「実測が予測以下」だった行の割合も示す（τ に近いほど良い。それ以外は空欄）。
            count = numel(page.Records); rows = cell(count, 16); ranks = page.ranks();
            page.RowOrder = page.displayOrder(ranks);
            for position = 1:count
                index = page.RowOrder(position); record = page.Records{index}; r2 = NaN; rmse = NaN;
                if ~isempty(record.Metrics), r2 = record.Metrics.Value(1); rmse = record.Metrics.Value(2); end
                saved = ''; if ~isempty(record.SavedPath), [~, base, extension] = fileparts(record.SavedPath); saved = [base extension]; end
                source_name = page.fileNameOf(record.Source);
                source_note = odbc_result_summary(record.Source);
                if ~isempty(source_note), source_name = [source_name ' / ' source_note]; end
                rows(position, :) = {record.Id, record.Run, record.Target, modeling_condition_label(record.Condition), ranks(index), r2, rmse, ...
                    ModelingPage.belowShare(record), ModelingPage.pinball(record), record.Scope, record.ShapStatus, record.Status, saved, strjoin(record.InputNames, ', '), ...
                    source_name, record.Note};
            end
            page.ModelTable.Data = cell2table(rows, 'VariableNames', ...
                {'ID', '実行', '目的変数', 'モデル', '順位', 'R2', 'RMSE', '実測が予測以下の割合', 'ピンボール損失', '評価データ', 'SHAP', '状態', '保存先', '説明変数', '入力ファイル', '備考'});
            page.ModelTable.ColumnWidth = {40, 44, 90, 150, 44, 80, 90, 90, 90, 120, 60, 54, 150, 200, 160, 'auto'};
        end
        function order = displayOrder(page, ranks)
            % 表示順：目的変数（最初に現れた順）→ 実行 → 順位（失敗は最後）→ 元の順。
            count = numel(page.Records); keys = zeros(count, 4); targets = strings(count, 1);
            for index = 1:count, targets(index) = string(page.Records{index}.Target); end
            [~, first_seen] = unique(targets, 'stable'); target_order = zeros(count, 1);
            for group = 1:numel(first_seen), target_order(targets == targets(first_seen(group))) = group; end
            for index = 1:count
                rank = ranks(index); if isnan(rank), rank = Inf; end
                keys(index, :) = [target_order(index), page.Records{index}.Run, rank, index];
            end
            [~, order] = sortrows(keys); order = order(:)';
        end
        function ranks = ranks(page)
            % 同じ実行・同じ目的変数・同じ損失関数のモデルどうしの順位（平均は RMSE、分位点はピンボール損失の小さい順）。
            ranks = model_rank_scores(page.Records);
        end
        function modelRowSelected(page, event)
            % 一覧は並べ替えて表示しているため、表示の行から Records の番号へ戻す。
            if isempty(event.Indices) || event.Indices(1, 1) > numel(page.RowOrder), return; end
            row = page.RowOrder(event.Indices(1, 1));
            if row ~= page.SelectedRow, page.selectRow(row); end
        end
        function highlightSelectedRow(page)
            removeStyle(page.ModelTable);
            if page.SelectedRow >= 1 && page.SelectedRow <= numel(page.Records)
                shown = find(page.RowOrder == page.SelectedRow, 1);
                if isempty(shown), return; end
                addStyle(page.ModelTable, uistyle('BackgroundColor', page.SELECTED_ROW_COLOR, 'FontColor', [0, 0, 0], 'FontWeight', 'bold'), ...
                    'row', shown);
            end
        end
        function [record, row] = selectedRecord(page)
            row = page.SelectedRow;
            if row < 1 || row > numel(page.Records)
                error('modeling:noRecord', '「④ 結果を比べて保存」の一覧で、対象のモデルを選んでください。');
            end
            record = page.Records{row};
            if isempty(record.Model), error('modeling:failedRecord', '学習に失敗したモデルは選べません。「状態」が成功の行を選んでください。'); end
        end
        function label = recordLabel(page, record)
            label = sprintf('%s / %s / %s', page.TITLES.(page.Kind), record.Target, modeling_condition_label(record.Condition));
        end
        function name = fileNameOf(~, source)
            [~, base, extension] = fileparts(source.FileName); name = [base extension];
        end
        function showRecord(page, record)
            panel = page.Result; panel.clear();
            panel.setSource(record.Source);
            if isempty(record.Model)
                panel.setHeadline(sprintf('%s / %s：学習に失敗しました。\n理由: %s', record.Target, modeling_condition_label(record.Condition), record.Note));
                return;
            end
            actual = record.Actual; predicted = record.Prediction; residual = actual - predicted;
            caution = '';
            if isempty(record.FoldId), caution = '（学習に使ったデータでの当てはまりです。未知データでの精度ではありません）'; end
            panel.setHeadline(sprintf('%s / %s / 評価データ: %s%s\nRMSE: %.6g    R²: %.6g    n = %d', record.Target, ...
                modeling_condition_label(record.Condition), record.Scope, caution, record.Metrics.Value(2), record.Metrics.Value(1), numel(actual)));
            view = EvaluationScatterView(panel.ChartTabs, actual, predicted, record.Source);
            [charts, chart_names] = view.charts(); panel.registerCharts(charts, chart_names);
            page.drawComparison(record);
            if strcmp(page.Kind, 'generic'), page.showQuantileBand(record); page.showImportance(record); end
            panel.setTable('評価指標', display_metric_names(page.metricTable(record)));
            if ~isempty(record.FoldId), panel.setTable('検証分割', record.FoldMetrics); end
            panel.setTable(page.TABLE_OUTPUT, page.outputTable(record));
            panel.setTable('列の要約', summarize_model_columns([record.Inputs, actual, predicted, residual], ...
                [string(record.InputNames), "Actual", "Predicted", "Residual"]));
            if isstruct(record.Details) && isfield(record.Details, 'Trace'), page.showPeriodSearch(record.Details); end
            if isstruct(record.Details) && isfield(record.Details, 'SearchTrace'), page.showSearch(record.Details); end
            if isa(record.Model, 'ProcessRegressionModel') && ~isempty(fieldnames(record.Model.Hyperparameters))
                panel.setTable(page.TABLE_HYPERPARAMETERS, page.hyperparameterTable(record));
            end
            if isa(record.Model, 'ProcessRegressionModel') && strcmp(record.Model.Method, 'ebm'), page.showEbmShapes(record.Model); end
            if ~isempty(record.Shap)
                page.showShap(record);
            end
            if isfield(record, 'ShapInteraction') && ~isempty(record.ShapInteraction), page.showShapInteraction(record); end
            if ~isempty(record.Verification), panel.setTable(page.TABLE_VERIFICATION, record.Verification); end
            panel.showCharts(); page.App.applyTheme();
        end
        function metrics = metricTable(~, record)
            metrics = addvars(record.Metrics, repmat(string(record.Scope), height(record.Metrics), 1), 'Before', 1, 'NewVariableNames', 'Scope');
            if ~isempty(record.FoldId)
                training = addvars(record.TrainingMetrics, repmat("学習データ", height(record.TrainingMetrics), 1), 'Before', 1, 'NewVariableNames', 'Scope');
                metrics = [metrics; training];
            end
        end
        function drawComparison(page, record)
            % 一覧と同じまとまり・指標で条件を比べる。
            current = find(cellfun(@(item) item.Id == record.Id, page.Records), 1);
            [~, scores, groups] = model_rank_scores(page.Records);
            members = find(groups == groups(current) & isfinite(scores));
            if numel(members) < 2, return; end
            labels = cellfun(@(item) modeling_condition_label(item.Condition), page.Records(members), 'UniformOutput', false);
            values = scores(members);
            selected = find(members == current, 1);
            metric = 'RMSE';
            if isQuantile(record.Condition), metric = 'ピンボール損失'; end
            ax = page.Result.addAxes(page.CHART_COMPARISON);
            bars = bar(ax, values, 'FaceColor', 'flat'); bars.CData = repmat([0.55, 0.70, 0.85], numel(values), 1);
            if ~isempty(selected), bars.CData(selected, :) = [0.12, 0.35, 0.58]; end
            ax.XTick = 1:numel(values); ax.XTickLabel = labels; ax.XTickLabelRotation = 20; ax.TickLabelInterpreter = 'none';
            ylabel(ax, sprintf('%s（%s）', metric, record.Scope)); grid(ax, 'on');
            title(ax, sprintf('%s：条件ごとの%s（濃い色が選択中。小さいほど良い）', record.Target, metric), 'Interpreter', 'none');
        end
        function showQuantileBand(page, record)
            % 分位点回帰のモデルを選んだとき、同じ方式・目的変数・評価データの分位点のモデルを重ねて、
            % 予測の範囲を描く。τ が2つ以上あるときだけ描く。
            [members, taus] = page.quantileMembers(record);
            if numel(taus) < 2, return; end
            actual = record.Actual(:); predictions = zeros(numel(actual), numel(members)); labels = strings(numel(members), 1);
            for index = 1:numel(members)
                other = page.Records{members(index)};
                predictions(:, index) = other.Prediction(:); labels(index) = string(modeling_condition_label(other.Condition));
            end
            [taus, order] = sort(taus); predictions = predictions(:, order); labels = labels(order);
            summary = quantile_band_summary(actual, predictions, taus, labels);
            page.Result.setTable(page.TABLE_QUANTILE, summary);
            % 並べ方1：中央に近い τ の予測の小さい順（範囲の幅と、実測が範囲に入るかが見やすい）。
            [~, middle] = min(abs(taus - 0.5)); valid = all(isfinite(predictions), 2);
            rows = find(valid); [~, sorted] = sort(predictions(rows, middle)); rows = rows(sorted);
            page.drawQuantileAxes(page.Result.addAxes(page.CHART_QUANTILE_SORTED), (1:numel(rows))', actual(rows), predictions(rows, :), taus, ...
                sprintf('中央に近い τ=%s の予測の小さい順', quantile_level_text(taus(middle))), summary);
            % 並べ方2：元ファイルの行の順（時間の順に並んだデータで、範囲の変化を追う）。
            positions = record.SourceRows(:); positions = positions(valid);
            page.drawQuantileAxes(page.Result.addAxes(page.CHART_QUANTILE_ROWS), positions, actual(valid), predictions(valid, :), taus, ...
                '元ファイルの行番号', summary);
        end
        function [members, taus] = quantileMembers(page, record)
            % 一括実行を優先し、1分位点ずつの学習では同じ入力・条件での過去の実行も使う。
            members = []; taus = [];
            if ~isQuantile(record.Condition), return; end
            runs = cellfun(@(item) item.Run, page.Records);
            groups = {find(runs == record.Run), find(runs ~= record.Run)};
            for group = 1:numel(groups)
                if numel(taus) >= 2, break; end
                for index = fliplr(reshape(groups{group}, 1, []))
                    other = page.Records{index};
                    if isempty(other.Model) || ~strcmp(other.Target, record.Target) || ...
                            ~strcmp(other.Condition.Regressor, record.Condition.Regressor) || ~isQuantile(other.Condition)
                        continue;
                    end
                    if other.Run ~= record.Run && ~sameQuantileEvaluation(record, other), continue; end
                    tau = other.Condition.Loss.Quantile;
                    if any(taus == tau), continue; end
                    members(end + 1) = index; taus(end + 1) = tau; %#ok<AGROW> 重ねるモデルの数は一覧を見るまで分からない
                end
            end
            taus = taus(:);
        end
        function drawQuantileAxes(~, ax, positions, actual, predictions, taus, x_label, summary)
            % 最小と最大の τ の線の間を帯で塗り、各 τ の線と実測の点を重ねる。
            hold(ax, 'on');
            patch(ax, [positions; flipud(positions)], [predictions(:, 1); flipud(predictions(:, end))], [0.55, 0.70, 0.85], ...
                'FaceAlpha', 0.25, 'EdgeColor', 'none', 'DisplayName', ...
                sprintf('予測の範囲（τ=%s〜%s）', quantile_level_text(taus(1)), quantile_level_text(taus(end))));
            colors = lines(numel(taus));
            for index = 1:numel(taus)
                plot(ax, positions, predictions(:, index), '-', 'Color', colors(index, :), 'LineWidth', 1.4, ...
                    'DisplayName', ['τ=' quantile_level_text(taus(index))]);
            end
            scatter(ax, positions, actual, 14, [0.15, 0.15, 0.15], 'filled', 'DisplayName', '実測');
            hold(ax, 'off'); grid(ax, 'on'); xlabel(ax, x_label); ylabel(ax, '目的変数');
            legend(ax, 'Location', 'eastoutside');
            inside = summary.("実測が範囲に入る割合")(end);
            title(ax, sprintf('分位点の重ね描き：実測が範囲に入る割合 %.1f%%（目安 %.0f%%）', 100 * inside, 100 * (taus(end) - taus(1))));
        end
        function showPeriodSearch(page, details)
            panel = page.Result; panel.setTable('周期の最適化', details.Trace);
            ax = panel.addAxes(page.CHART_PERIOD);
            valid = details.Trace.Succeeded; [periods, order] = sort(details.Trace.Period(valid));
            likelihood = details.Trace.LogLikelihood(valid);
            plot(ax, periods, likelihood(order), '.-', 'DisplayName', '評価した候補'); hold(ax, 'on');
            scatter(ax, details.Period, details.LogLikelihood, 60, 'filled', 'DisplayName', '採用した周期');
            xlabel(ax, '周期（nm）'); ylabel(ax, details.Criterion);
            title(ax, sprintf('採用した周期 %.6g nm（尤度が最も大きい候補）', details.Period));
            legend(ax, 'Location', 'best'); grid(ax, 'on');
        end
        function showImportance(page, record)
            % 汎用回帰の変数重要度：どの方式でも Permutation Importance、PLS では VIP も表示する。
            % Permutation Importance は学習に使ったデータで計算し、一度計算した結果は記録に残して再計算しない。
            if isfield(record, 'Importance') && ~isempty(record.Importance)
                importance = record.Importance;
            else
                predictor = @(x) page.App.Services.Predictor(record.Model, x);
                importance = calc_permutation_importance(predictor, record.Inputs, record.Actual, record.InputNames, page.PERMUTATION_REPEATS, 0);
                row = page.SelectedRow;
                if row >= 1 && row <= numel(page.Records) && page.Records{row}.Id == record.Id
                    page.Records{row}.Importance = importance;
                end
            end
            output = importance.Table; vip = [];
            if isa(record.Model, 'ProcessRegressionModel') && ~isempty(record.Model.Vip)
                vip = record.Model.Vip(:); output.VIP = vip;
            end
            page.Result.setTable(page.TABLE_IMPORTANCE, output);
            [~, order] = sort(output.("RMSEの増加"));
            ax = page.Result.addAxes(page.CHART_PERMUTATION); hold(ax, 'on');
            barh(ax, output.("RMSEの増加")(order), 'FaceColor', [0.12, 0.35, 0.58]);
            errorbar(ax, output.("RMSEの増加")(order), 1:height(output), output.("RMSEの増加の標準偏差")(order), 'horizontal', ...
                'k', 'LineStyle', 'none', 'CapSize', 4);
            ax.YTick = 1:height(output); ax.YTickLabel = output.("説明変数")(order); ax.TickLabelInterpreter = 'none';
            xlabel(ax, sprintf('並べ替えたときの RMSE の増加（元の RMSE %.4g、%d回の平均と標準偏差）', importance.BaseRMSE, importance.Repeats));
            title(ax, 'Permutation Importance（大きいほど予測に効いている。学習に使ったデータで計算）'); grid(ax, 'on'); hold(ax, 'off');
            if isempty(vip), return; end
            ax = page.Result.addAxes(page.CHART_VIP); hold(ax, 'on');
            [~, order] = sort(vip); barh(ax, vip(order), 'FaceColor', [0.30, 0.55, 0.35]);
            xline(ax, 1, '--', '目安 1');
            ax.YTick = 1:numel(vip); ax.YTickLabel = record.InputNames(order); ax.TickLabelInterpreter = 'none';
            xlabel(ax, 'VIP'); title(ax, 'VIP（PLSの各成分への寄与。1を超える変数が重要とされる目安）'); grid(ax, 'on'); hold(ax, 'off');
        end
        function output = hyperparameterTable(~, record)
            % 学習に使ったハイパーパラメータ（探索した項目は採用した値）。
            model = record.Model; specs = hyperparameter_specs(model.Method); searched = strings(0, 1);
            if isstruct(record.Details) && isfield(record.Details, 'SearchParameters'), searched = string({record.Details.SearchParameters.Name}); end
            labels = string({specs.Label})'; values = arrayfun(@(spec) model.Hyperparameters.(spec.Name), specs);
            how = repmat("指定値", numel(specs), 1); how(ismember(string({specs.Name}), searched)) = "探索で採用";
            output = table(labels, values(:), how, string({specs.Description})', 'VariableNames', {'パラメータ', '値', '決め方', '説明'});
        end
        function showSearch(page, details)
            % ハイパーパラメータ探索の結果：試行ごとの表、試行順の RMSE と最良の推移、各パラメータと RMSE の関係。
            panel = page.Result; trace = details.SearchTrace; panel.setTable(page.TABLE_SEARCH, trace);
            ok = trace.("状態") == "成功"; modes = struct('grid', 'グリッドサーチ', 'random', 'ランダムサーチ');
            % 分位点回帰ではピンボール損失、それ以外は RMSE で試行を比べる。
            score_name = 'CV_RMSE'; best_name = 'それまでの最良RMSE'; score_text = 'RMSE';
            if ismember('CV_ピンボール損失', trace.Properties.VariableNames)
                score_name = 'CV_ピンボール損失'; best_name = 'それまでの最良ピンボール損失'; score_text = 'ピンボール損失';
            end
            score = trace.(score_name);
            ax = panel.addAxes(page.CHART_SEARCH_TRACE); hold(ax, 'on');
            scatter(ax, trace.("試行")(ok), score(ok), 36, 'filled', 'DisplayName', '各試行');
            stairs(ax, trace.("試行"), trace.(best_name), 'LineWidth', 1.8, 'DisplayName', 'それまでの最良');
            chosen = trace.("採用");
            scatter(ax, trace.("試行")(chosen), score(chosen), 120, 'p', 'filled', 'DisplayName', '採用した値');
            xlabel(ax, '試行の順番'); ylabel(ax, sprintf('交差検証の %s（%d分割）', score_text, details.SearchFolds)); grid(ax, 'on');
            legend(ax, 'Location', 'best');
            title(ax, sprintf('%s の推移（%d試行。小さいほど良い）', modes.(details.SearchMode), height(trace))); hold(ax, 'off');
            % 各パラメータの値と RMSE を並べた図（パネル）。1つの図としても、1枚ずつでも書き出せる。
            labels = {details.SearchParameters.Label}; count = numel(labels);
            tab = panel.addChartTab(page.CHART_SEARCH_EFFECT); holder = uigridlayout(tab, [1, 1]); holder.Padding = [4, 4, 4, 4];
            container = uipanel(holder, 'BorderType', 'none');
            columns = min(count, 3); plots = uigridlayout(container, [ceil(count / columns), columns]); plots.Padding = [0, 0, 0, 0];
            charts = {container}; names = {page.CHART_SEARCH_EFFECT};
            for index = 1:count
                ax = uiaxes(plots); values = trace.(labels{index});
                scatter(ax, values(ok), score(ok), 36, 'filled'); hold(ax, 'on');
                % 同じ値の試行の中で最も良い RMSE を線で結び、値による傾向を見やすくする。
                levels = unique(values(ok)); best = arrayfun(@(level) min(score(ok & values == level)), levels);
                plot(ax, levels, best, '-', 'LineWidth', 1.5); hold(ax, 'off');
                if numel(levels) > 2 && all(levels > 0) && max(levels) / min(levels) >= 50, ax.XScale = 'log'; end
                xlabel(ax, labels{index}, 'Interpreter', 'none'); ylabel(ax, ['CV ' score_text]); grid(ax, 'on');
                title(ax, labels{index}, 'Interpreter', 'none');
                charts{end + 1} = ax; names{end + 1} = sprintf('%s：%s', page.CHART_SEARCH_EFFECT, labels{index}); %#ok<AGROW>
            end
            panel.registerCharts(charts, names);
        end
        function showEbmShapes(page, model)
            % EBM は各説明変数の効果（形状関数）と、選ばれた交互作用の組の効果をそのまま図にできる。
            booster = model.Booster; count = min(numel(model.PredictorNames), page.MAX_SHAPE_CHARTS);
            tab = page.Result.addChartTab(page.CHART_EBM_SHAPES); holder = uigridlayout(tab, [1, 1]); holder.Padding = [4, 4, 4, 4];
            container = uipanel(holder, 'BorderType', 'none'); total = count + size(booster.Pairs, 1);
            columns = min(total, 3); plots = uigridlayout(container, [ceil(total / columns), columns]); plots.Padding = [0, 0, 0, 0];
            charts = {container}; names = {page.CHART_EBM_SHAPES};
            [categorical, levels] = model.categoricalInfo();
            for feature = 1:count
                ax = uiaxes(plots); [positions, values] = booster.shape(feature);
                if categorical(feature)
                    % 質的変数は水準ごとの効果を棒で表す。
                    bar(ax, positions, values); ax.XTick = positions; ax.XTickLabel = cellstr(string(levels{feature}));
                    ax.TickLabelInterpreter = 'none';
                else
                    stairs(ax, positions, values, 'LineWidth', 1.8);
                end
                yline(ax, 0, ':');
                xlabel(ax, model.PredictorNames{feature}, 'Interpreter', 'none'); ylabel(ax, '予測への効果'); grid(ax, 'on');
                title(ax, sprintf('f(%s)', model.PredictorNames{feature}), 'Interpreter', 'none');
                charts{end + 1} = ax; names{end + 1} = sprintf('EBMの形：%s', model.PredictorNames{feature}); %#ok<AGROW>
            end
            for pair = 1:size(booster.Pairs, 1)
                ax = uiaxes(plots); first = booster.Pairs(pair, 1); second = booster.Pairs(pair, 2);
                imagesc(ax, booster.PairTerms{pair}'); colorbar(ax); ax.YDir = 'normal';
                xlabel(ax, sprintf('%s の区間', model.PredictorNames{first}), 'Interpreter', 'none');
                ylabel(ax, sprintf('%s の区間', model.PredictorNames{second}), 'Interpreter', 'none');
                title(ax, sprintf('交互作用 f(%s, %s)', model.PredictorNames{first}, model.PredictorNames{second}), 'Interpreter', 'none');
                charts{end + 1} = ax; names{end + 1} = sprintf('EBMの交互作用：%s × %s', model.PredictorNames{first}, model.PredictorNames{second}); %#ok<AGROW>
            end
            page.Result.registerCharts(charts, names);
        end
        function output = outputTable(~, record)
            % 元データの説明変数（入力ファイルの列名）・目的変数と、予測値・残差・SHAP値を1つの表へまとめる。
            % 交差検証では「予測値」は学習に使っていない分割での予測で、全データで学習したモデルの値も並べる。
            parts = struct('SourceRows', record.SourceRows, 'InputColumns', {record.Columns}, 'Inputs', record.Inputs, ...
                'TargetName', record.Target, 'Actual', record.Actual, 'Predicted', record.Prediction, 'Extra', table());
            if ~isempty(record.FoldId)
                parts.Extra = table(record.FoldId, record.TrainingPrediction, ...
                    'VariableNames', {'検証分割', [record.Target '_全データモデルの予測値']});
            end
            if ~isempty(record.Shap)
                parts.ShapColumns = strcat('SHAP_', record.InputNames); parts.ShapValues = record.Shap.Values;
            end
            output = combine_model_outputs(parts);
        end
        function showShap(page, record)
            panel = page.Result; names = record.InputNames; values = record.Shap.Values;
            options = struct('Edition', page.App.Edition, 'AllowSwingFit', ~strcmp(page.Kind, 'apc'), ...
                'PeriodOptions', record.PeriodOptions, 'Explainer', record.Shap.Explainer);
            [charts, chart_names] = plot_shap_figures(panel.ChartTabs, values, record.Shap.Inputs, names, options);
            panel.registerCharts(charts, chart_names);
        end
    end
    methods (Static, Access = private)
        function share = belowShare(record)
            % 分位点回帰の条件だけ、評価データ（交差検証では学習に使っていない行の予測）で実測が予測以下の行の割合を返す。
            share = NaN;
            if ~isQuantile(record.Condition) || isempty(record.Prediction)
                return;
            end
            % 時系列の交差検証で予測のない行（NaN）は除く。
            evaluated = isfinite(record.Prediction(:));
            share = mean(record.Actual(evaluated) <= record.Prediction(evaluated));
        end
        function value = pinball(record)
            % 分位点回帰の条件だけ、評価データでのピンボール損失（分位点のモデルの順位に使う値）。それ以外は空欄。
            value = NaN;
            if ~isnan(ModelingPage.belowShare(record))
                value = ProcessRegressionModel.pinballLoss(record.Actual, record.Prediction, record.Condition.Loss.Quantile);
            end
        end
    end
end

function result = isQuantile(condition)
result = isfield(condition, 'Loss') && ~isempty(condition.Loss) && strcmp(condition.Loss.Type, 'quantile');
end

function same = sameQuantileEvaluation(record, other)
% 元の行番号だけでは、異なるファイルや分割でも一致することがある。
same = isequaln(record.Source, other.Source) && isequal(record.InputNames, other.InputNames) && ...
    isequal(record.Columns, other.Columns) && isequaln(record.FoldId, other.FoldId) && ...
    isequaln(rmfield(record.Condition, 'Loss'), rmfield(other.Condition, 'Loss'));
end
