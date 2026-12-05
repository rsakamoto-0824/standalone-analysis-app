classdef ModelUsePage < AppPage
    % 学習済みモデルを使う画面（保存モデルで推定・SHAP）。推定と SHAP 解析を1つにまとめた。
    % 左で ① モデル → ② データ → ③ 列の割当 → ④ 実行 の順に進み、右に推定結果と SHAP（分布・依存図）を表示する。
    % どの保存モデル（APC・Swing Curve・汎用回帰・面内）でも、SHAP 依存図を表示できる。
    properties (SetAccess = private)
        ModelChoice
        ModelInfo
        Source
        Mapper
        DeriveRadius
        Actual
        ComputeShap
        DenoiseShap
        SelectionState
        RunButton
        Views
        ResultTab
        PreviewTab
        Preview
        Result
        Model = []
        ModelEntry = []
        IsInPlaneModel = false
    end
    properties (Access = private)
        ModelListener
    end
    properties (Constant)
        LEFT_WIDTH = 440
        % 推定を何行ずつ計算するか（その間に途中停止のボタンを確かめる）。
        PREDICT_CHUNK_ROWS = 5000
        NO_MODEL = 0
        NO_ACTUAL = '(実測値なし)'
        IN_PLANE_ROLES = {'X', 'Y'}
        RADIUS_ROW_HEIGHT = 26
        DENOISE_ROW_HEIGHT = 26
        TABLE_OUTPUT = '出力（入力・予測・SHAPを並べた表）'
    end
    methods
        function page = ModelUsePage(app, parent)
            page@AppPage(app, parent);
            page.Body.ColumnWidth = {page.LEFT_WIDTH, '1x'}; page.Body.RowHeight = {'1x'};
            page.buildInputs(); page.buildResults();
            page.ModelListener = addlistener(app.Models, 'Changed', @(~, ~) page.refreshModelChoices());
            page.refreshModelChoices(); page.updateSelectionState();
            page.message(['① 学習済みMATを開く（または起動中に学習したモデルを選ぶ）→ ② データを開く → ③ 列を割り当てる → ④ 実行。' ...
                '「SHAPも計算する」を選ぶと、どのモデルでも SHAP の分布と依存図を表示します。']);
        end
        function delete(page)
            delete(page.ModelListener);
        end

        % ---------- 操作の入口（テストからも使う） ----------
        function openModel(page, path)
            % MATを読み込み、起動中のモデル一覧へ加えて選択する。
            model = page.App.Services.LoadModel(path);
            [~, base, extension] = fileparts(path);
            id = page.App.Models.add(model, ['MAT: ' base extension], 'loaded');
            page.selectModel(id);
            page.message(['モデルを読み込みました: ' base extension]);
        end
        function selectModel(page, id)
            page.refreshModelChoices(); page.ModelChoice.Value = id; page.modelChanged();
        end
        function run(page)
            dialog = [];
            try
                % 進捗中に別のSQL画面からデータを取り込んでも、今回の推定と評価には同じ入力を使う。
                input = page.captureRunInputs();
                page.Result.clear();
                page.Result.setSource(input.Source);
                if input.DenoiseShap || input.ComputeShap
                    dialog = page.App.startProgress('推定・SHAP', '推定と SHAP の計算をしています。行数が多いと時間がかかります。', true);
                else
                    dialog = page.App.startProgress('推定', '推定しています。', true);
                end
                reporter = AnalysisController.progressReporter(dialog, '推定を中止しました。今回の結果は表示していません。');
                prediction = page.runModel(input, reporter);
                page.evaluate(input, prediction);
                AnalysisController.closeProgress(dialog);
                page.Views.SelectedTab = page.ResultTab; page.App.applyTheme();
                page.message('処理が終わりました。右の結果を確認してください。');
            catch err
                AnalysisController.closeProgress(dialog); page.showError(err);
            end
        end
        function onSettingsChanged(~)
        end
        function onShown(page)
            page.refreshModelChoices();
        end
    end

    methods (Access = private)
        % ================= 画面の作成 =================
        function buildInputs(page)
            left = uigridlayout(page.Body, [5, 1]); left.Padding = [0, 0, 0, 0];
            left.RowHeight = {158, 104, '1x', 30, 38};
            panel = AppPage.section(left, '① モデルを選ぶ');
            grid = uigridlayout(panel, [3, 2]); grid.RowHeight = {30, 30, '1x'}; grid.ColumnWidth = {150, '1x'};
            uibutton(grid, 'Text', '学習済みMATを開く', 'ButtonPushedFcn', @(~, ~) page.chooseModel());
            uilabel(grid, 'Text', '信頼できる作成元のMATだけを開いてください。', 'WordWrap', 'on');
            uilabel(grid, 'Text', '使用するモデル');
            page.ModelChoice = uidropdown(grid, 'Items', {'(モデル未選択)'}, 'ItemsData', page.NO_MODEL, 'Value', page.NO_MODEL, ...
                'ValueChangedFcn', @(~, ~) page.modelChanged(), 'Tooltip', '読み込んだMATと、この起動中に学習したモデルから選べます。');
            page.ModelInfo = uitextarea(grid, 'Editable', 'off', 'Value', {'モデルを選ぶと、説明変数の名前と順序を表示します。'});
            page.ModelInfo.Layout.Column = [1, 2];

            panel = AppPage.section(left, '② データを開く');
            grid = uigridlayout(panel, [1, 1]); grid.Padding = [8, 6, 8, 6];
            page.Source = DataSourceControl(page, grid); page.Source.LoadedFcn = @(data) page.dataLoaded(data);

            panel = AppPage.section(left, '③ 列を割り当てる');
            rows = {0, '1x', 30, 26, 0};
            grid = uigridlayout(panel, [numel(rows), 2]); grid.RowHeight = rows; grid.ColumnWidth = {150, '1x'};
            page.DeriveRadius = uicheckbox(grid, 'Text', 'X・Yから半径を計算する', 'Visible', 'off', ...
                'ValueChangedFcn', @(~, ~) page.radiusModeChanged(), ...
                'Tooltip', '面内モデルにX・Y座標の2列を割り当てる場合に選びます。3列目の半径はX・Yから求めます。');
            page.DeriveRadius.Layout.Row = 1; page.DeriveRadius.Layout.Column = [1, 2];
            holder = uigridlayout(grid, [1, 1]); holder.Padding = [0, 0, 0, 0]; holder.Layout.Column = [1, 2];
            holder.Layout.Row = 2;
            page.Mapper = ColumnMapper(holder); page.Mapper.ChangedFcn = @() page.inputsChanged();
            uilabel(grid, 'Text', '評価用の実測列（任意）', 'Tooltip', '選ぶと、推定値との誤差（RMSE・R²など）も計算します。');
            page.Actual = uidropdown(grid, 'Items', {page.NO_ACTUAL}, 'Enable', 'off', 'ValueChangedFcn', @(~, ~) page.inputsChanged());
            page.ComputeShap = uicheckbox(grid, 'Text', sprintf('SHAPも計算する（分布・依存図。先頭最大%d行）', page.App.Constants.MAX_SHAP_POINTS), ...
                'Value', true, 'ValueChangedFcn', @(~, ~) page.inputsChanged(), ...
                'Tooltip', 'どのモデルでも、各説明変数の SHAP 値と依存図を表示します。外すと推定だけを早く行います。');
            page.ComputeShap.Layout.Column = [1, 2];
            page.DenoiseShap = uicheckbox(grid, 'Text', '膜厚のノイズ除去用SHAPを出力', 'Visible', 'off', ...
                'Tooltip', 'Swing Curveの膜厚のSHAP値だけを、ノイズ除去用のshap_resist列に出力します。');
            page.DenoiseShap.Layout.Row = 5; page.DenoiseShap.Layout.Column = [1, 2];

            page.SelectionState = AppPage.stateLabel(left);
            page.RunButton = AppPage.primaryButton(left, '④ 推定・SHAPを実行', @(~, ~) page.run());
        end
        function buildResults(page)
            page.Views = uitabgroup(page.Body);
            page.ResultTab = uitab(page.Views, 'Title', '結果'); grid = uigridlayout(page.ResultTab, [1, 1]);
            page.Result = ResultPanel(page, grid, '左の①〜④を進めると、ここに結果を表示します。');
            page.PreviewTab = uitab(page.Views, 'Title', '入力プレビュー'); grid = uigridlayout(page.PreviewTab, [1, 1]);
            page.Preview = uitable(grid, 'RowName', 'numbered'); page.Source.PreviewTable = page.Preview;
        end

        % ================= ① モデル =================
        function chooseModel(page)
            try
                path = page.App.chooseOpenFile({'*.mat', '学習済みモデル（*.mat）'}, '学習済みモデルを選択');
                if isempty(path), page.message('学習済モデルの選択がキャンセルされました'); return; end
                page.openModel(path);
            catch err
                page.showError(err);
            end
        end
        function refreshModelChoices(page)
            [labels, ids] = page.App.Models.list();
            if isempty(ids)
                set(page.ModelChoice, 'Items', {'(モデル未選択：MATを開くか、学習画面でモデルを作ります)'}, 'ItemsData', page.NO_MODEL, 'Value', page.NO_MODEL);
                return;
            end
            selected = page.ModelChoice.Value;
            items = [{'(モデル未選択)'}, labels]; data = [page.NO_MODEL, ids];
            if ~ismember(selected, data), selected = page.NO_MODEL; end
            set(page.ModelChoice, 'Items', items, 'ItemsData', data, 'Value', selected);
        end
        function modelChanged(page)
            previous_id = page.NO_MODEL;
            if ~isempty(page.ModelEntry), previous_id = page.ModelEntry.Id; end
            id = page.ModelChoice.Value; page.Model = []; page.ModelEntry = [];
            if id ~= page.NO_MODEL
                page.ModelEntry = page.App.Models.get(id); page.Model = page.ModelEntry.Model;
            end
            changed = id ~= previous_id;
            page.refreshRadiusControl(changed);
            if id == page.NO_MODEL
                page.ModelInfo.Value = {'モデルを選ぶと、説明変数の名前と順序を表示します。'};
            else
                page.ModelInfo.Value = page.describeModel();
            end
            page.refreshDenoiseControl(changed);
            page.refreshRoles(~changed);
        end
        function lines = describeModel(page)
            model = page.Model; names = page.displayNames();
            if page.IsInPlaneModel, names = [page.IN_PLANE_ROLES, {'半径（X・Yから自動計算）'}]; end
            lines = {page.ModelEntry.Label; ['説明変数（順序どおり）: ' strjoin(names, ', ')]};
            if ~isequal(names, model.PredictorNames)
                lines{end + 1} = ['モデル内の変数名: ' strjoin(model.PredictorNames, ', ')];
            end
            if isa(model, 'ProcessRegressionModel')
                lines{end + 1} = sprintf('学習データ %d行 / 方式: %s', model.NumObservations, model.methodLabel());
            else
                lines{end + 1} = sprintf('学習データ %d行 / ResponseName: %s / kernel: %s', model.NumObservations, ...
                    char(string(model.ResponseName)), model_kernel_name(model.KernelFunction));
            end
            periodic = swing_kernel_info(model.KernelFunction);
            if ~isempty(periodic), lines{end + 1} = sprintf('swingperiodic の周期: %.8g nm', periodic.Period); end
        end
        function names = displayNames(page)
            % 起動中に学習したモデルは、学習時の列名を表示に使う（汎用GPRのMAT内は x1, x2…）。
            names = page.Model.PredictorNames;
            record = page.ModelEntry.Record;
            if ~isempty(record) && isfield(record, 'InputNames') && numel(record.InputNames) == numel(names)
                names = record.InputNames;
            end
            names = cellstr(string(names(:)'));
        end

        function matches = supportsRadiusDerivation(page)
            % 学習入力で半径の関係が成り立つ汎用モデルもある。関係は手動で選べる条件にだけ使う。
            matches = false;
            if ~isa(page.Model, 'RegressionGP') || ~ismember(page.ModelEntry.Kind, {'loaded', 'in_plane'}), return; end
            training = page.Model.X;
            if ~isnumeric(training) || isempty(training) || size(training, 2) ~= 3, return; end
            expected = sqrt(double(training(:, 1)).^2 + double(training(:, 2)).^2);
            actual = double(training(:, 3));
            % 元の座標を単精度で学習したモデルも、丸めの範囲で判定する。
            tolerance = 4 * double(eps('single')) * max(expected, 1);
            matches = all(isfinite(expected) & isfinite(actual) & abs(expected - actual) <= tolerance);
        end

        function refreshRadiusControl(page, reset)
            supported = page.supportsRadiusDerivation();
            if ~supported
                page.DeriveRadius.Value = false;
            elseif reset
                % 保存MATだけでは学習方式を特定できないので、明示された面内モデルだけ初期選択する。
                page.DeriveRadius.Value = strcmp(page.ModelEntry.Kind, 'in_plane');
            end
            page.IsInPlaneModel = supported && page.DeriveRadius.Value;
            page.DeriveRadius.Visible = matlab.lang.OnOffSwitchState(supported);
            heights = page.DeriveRadius.Parent.RowHeight;
            heights{page.DeriveRadius.Layout.Row} = page.RADIUS_ROW_HEIGHT * supported;
            page.DeriveRadius.Parent.RowHeight = heights;
        end

        function radiusModeChanged(page)
            page.IsInPlaneModel = logical(page.DeriveRadius.Visible) && page.DeriveRadius.Value;
            page.ModelInfo.Value = page.describeModel();
            page.refreshRoles();
        end

        function refreshDenoiseControl(page, reset)
            supported = ~isempty(page.Model) && isa(page.Model, 'RegressionGP') && istable(page.Model.X) && ...
                strcmp(page.Model.PredictorNames{end}, 'RESIST_TH');
            if reset || ~supported, page.DenoiseShap.Value = false; end
            page.DenoiseShap.Visible = matlab.lang.OnOffSwitchState(supported);
            heights = page.DenoiseShap.Parent.RowHeight;
            heights{page.DenoiseShap.Layout.Row} = page.DENOISE_ROW_HEIGHT * supported;
            page.DenoiseShap.Parent.RowHeight = heights;
        end

        % ================= ② データ・③ 割当 =================
        function dataLoaded(page, data)
            selected = page.NO_ACTUAL;
            if any(strcmp(data.Headers, page.Actual.Value)), selected = page.Actual.Value; end
            set(page.Actual, 'Items', [{page.NO_ACTUAL}, data.Headers], 'Value', selected, 'Enable', 'on');
            page.Views.SelectedTab = page.PreviewTab; page.refreshRoles();
            page.message(sprintf('%s を読み込みました（%d行）。', page.Source.fileName(), size(data.Cells, 1)));
        end
        function refreshRoles(page, keep_selections)
            if nargin < 2, keep_selections = true; end
            roles = {}; headers = {};
            if ~isempty(page.Source.Data), headers = page.Source.Data.Headers; end
            if ~isempty(page.Model)
                roles = page.displayNames();
                if page.IsInPlaneModel, roles = page.IN_PLANE_ROLES; end
            end
            page.Mapper.setRoles(roles, headers, 'モデルを選ぶと、説明変数ごとの割当欄を表示します。', ...
                KeepSelections=keep_selections, ShowWithoutData=true);
            page.inputsChanged();
        end
        function inputsChanged(page)
            page.updateSelectionState();
        end
        function updateSelectionState(page)
            % 確認ボタンはない。準備の状況を表示し、列の中身は実行時に自動で確認する。
            if isempty(page.Model)
                page.setState(page.SelectionState, '①でモデルを選んでください。', false);
            elseif isempty(page.Source.Data)
                page.setState(page.SelectionState, '②でデータを開いてください。', false);
            elseif any(strcmp(page.Mapper.selection(), ColumnMapper.NONE))
                page.setState(page.SelectionState, '③で、すべての説明変数に入力列を選んでください。', false);
            else
                page.setState(page.SelectionState, sprintf('準備ができました（%d行 × %d列）。列の中身は実行時に自動で確認します。', ...
                    size(page.Source.Data.Cells, 1), numel(page.Mapper.Roles)), true);
            end
        end
        function input = captureRunInputs(page)
            if isempty(page.Model), error('AnalysisApp:noModel', '①でモデルを選んでください。'); end
            source = page.Source.Data;
            if isempty(source), error('AnalysisApp:noInput', '②で入力ファイルを開いてください。'); end
            page.Mapper.requireComplete();
            mapping = page.Mapper.mapping();
            target = ''; actual = [];
            if ~strcmp(page.Actual.Value, page.NO_ACTUAL)
                target = page.Actual.Value;
                if any(strcmp(mapping(:, 3), target))
                    error('AnalysisApp:responseLeak', '実測列に、説明変数と同じ列は指定できません。');
                end
                actual = extract_numeric_columns(source, {target});
            end
            settings = page.settings();
            if settings.Bins > 0, validate_bin_count(settings.Bins, 'AnalysisApp'); end
            input.Source = source;
            input.ModelEntry = page.ModelEntry;
            input.Matrix = model_input_matrix(source, mapping, input.ModelEntry.Model);
            input.InputColumns = mapping(:, 3)';
            input.Roles = string(page.Mapper.Roles);
            input.DisplayNames = page.displayNames();
            input.Target = target;
            input.Actual = actual;
            input.Bins = settings.Bins;
            input.IsInPlane = page.IsInPlaneModel;
            input.ComputeShap = page.ComputeShap.Value;
            input.DenoiseShap = page.DenoiseShap.Value;
            input.Services = page.App.Services;
        end

        % ================= ④ 実行 =================
        function prediction = runModel(page, input, reporter)
            % 推定し、選んだときは SHAP も計算する。面内推定は X・Y から半径を求めてモデルへ渡すため、SHAP も3変数で計算する。
            % reporter（進捗の関数）で途中停止を受け付ける。推定は PREDICT_CHUNK_ROWS 行ずつ計算し、そのたびに確かめる。
            % SHAP（とノイズ除去）は1回の計算のため、始まったら終わってから止まる。
            matrix = input.Matrix; model = input.ModelEntry.Model; services = input.Services;
            names = input.DisplayNames; extra = table();
            shap_columns = {}; shap_values = []; explainer = []; values = []; shap_inputs = matrix;
            limit = min(size(matrix, 1), page.App.Constants.MAX_SHAP_POINTS);
            if input.IsInPlane
                [prediction, outside, warnings] = predict_in_plane(model, matrix);
                extra = table(outside, 'VariableNames', {'OutsideTrainingRange'});
                page.showWarnings(warnings);
                shap_inputs = [matrix, sqrt(matrix(:, 1).^2 + matrix(:, 2).^2)]; names = model.PredictorNames;
            else
                count = size(matrix, 1); prediction = zeros(count, 1);
                for first = 1:page.PREDICT_CHUNK_ROWS:count
                    part = first:min(first + page.PREDICT_CHUNK_ROWS - 1, count);
                    reporter(first - 1, count, sprintf('推定しています（%d / %d 行）', first - 1, count));
                    values_part = services.Predictor(model, matrix(part, :)); prediction(part) = values_part(:);
                end
            end
            if input.DenoiseShap || input.ComputeShap
                reporter(1, 1, 'SHAP を計算しています（この計算は、始まると終わってから止まります）');
            end
            if input.DenoiseShap
                [resist, explainer, values] = services.Denoise(model, matrix(:, 1:end-1), matrix(:, end));
                shap_columns = {'shap_resist'}; shap_values = resist; shap_inputs = matrix;
            elseif input.ComputeShap
                shap_inputs = shap_inputs(1:limit, :);
                [explainer, values] = services.Shap(model, shap_inputs);
                shap_columns = strcat('SHAP_', cellstr(string(names))); shap_values = values;
                if limit < size(matrix, 1)
                    page.message(sprintf('SHAPは先頭%d行で計算しました（推定は全行）。それ以降の行のSHAPは出力で空欄です。', limit));
                end
            end
            parts = struct('SourceRows', input.Source.RowNumbers, 'InputColumns', {input.InputColumns}, 'Inputs', matrix, ...
                'TargetName', input.Target, 'Actual', input.Actual, 'Predicted', prediction, 'Extra', extra, ...
                'ShapColumns', {shap_columns}, 'ShapValues', shap_values);
            page.Result.setTable(page.TABLE_OUTPUT, combine_model_outputs(parts));
            if ~isempty(values)
                % APC学習で作ったモデルには、Swing Curveのカーブ評価を付けない。
                allow_fit = ~strcmp(input.ModelEntry.Kind, 'apc'); period_options = swing_period_options();
                record = input.ModelEntry.Record;
                if ~isempty(record) && isfield(record, 'PeriodOptions'), period_options = record.PeriodOptions; end
                options = struct('Edition', page.App.Edition, 'AllowSwingFit', allow_fit, 'PeriodOptions', period_options, 'Explainer', explainer);
                [charts, chart_names] = plot_shap_figures(page.Result.ChartTabs, values, shap_inputs, cellstr(string(names)), options);
                page.Result.registerCharts(charts, chart_names);
            end
        end
        function evaluate(page, input, prediction)
            names = input.Roles; panel = page.Result; label = input.ModelEntry.Label;
            matrix = input.Matrix; actual = input.Actual;
            if ~isempty(actual) && numel(prediction) >= 2
                metrics = evaluate_predictions(actual, prediction, input.Bins);
                panel.setTable('評価指標', display_metric_names(metrics));
                panel.setTable('列の要約', summarize_model_columns([matrix, actual, prediction, actual - prediction], ...
                    [names, "Actual", "Predicted", "Residual"]));
                view = EvaluationScatterView(panel.ChartTabs, actual, prediction, input.Source);
                [charts, chart_names] = view.charts(); panel.registerCharts(charts, chart_names);
                panel.setHeadline(sprintf('%s\nRMSE: %.6g    R²: %.6g    n = %d（読み込んだデータで評価。学習に未使用かは利用者が確認）', ...
                    label, metrics.Value(2), metrics.Value(1), numel(actual)));
            elseif numel(prediction) >= 2
                panel.setTable('列の要約', summarize_model_columns([matrix, prediction], [names, "Predicted"]));
                panel.setHeadline(sprintf('%s\n%d件を処理しました。実測列を選んでいないため、RMSE・R² は計算していません。', label, numel(prediction)));
            else
                panel.setHeadline(sprintf('%s\n1件の結果です。評価と要約には2件以上が必要です。', label));
            end
            if isempty(panel.validCharts())
                panel.showTable(page.TABLE_OUTPUT);
            else
                panel.showCharts();
            end
        end
    end
end
