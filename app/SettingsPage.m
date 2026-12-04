classdef SettingsPage < AppPage
    % 設定の画面。保存した内容は次回の起動にも反映する。
    % 設定を変えても、表示中の結果や学習済みモデルの一覧は消さない（次の実行から反映）。
    properties (SetAccess = private)
        Fields = struct()
        PathInfo
        % ODBC のパスワード欄（Pro 版）。伏せ字で入れ、設定ファイルには保存しない（起動中だけ App.OdbcPassword に持つ）。
        OdbcPassword = []
        OdbcTestButton = []
        OdbcTestStatus = []
    end
    properties (Constant)
        LABEL_WIDTH = 300
        FIELD_WIDTH = 320
        THEMES = {'ライト', 'ダーク'}
        FONT_SIZE_LIMITS = [8, 20]
        MAX_BINS = 1000
        MAX_FACTORS = 8
        MAX_RUNS = 300
        MAX_SEED = 2^32 - 1
        ODBC_MAX_ROWS = 1000000
        ODBC_MAX_TIMEOUT = 3600
        ODBC_TEST_MAX_TIMEOUT = 15
        BASE_ROWS = 18
        ODBC_ROWS = 8
    end
    methods
        function page = SettingsPage(app, parent)
            page@AppPage(app, parent);
            constants = app.Constants; limits = furnace_constants();
            % 保存ボタンは常に見える位置へ置き、項目の一覧だけをスクロールさせる。
            outer = uigridlayout(page.Body, [3, 1]); outer.RowHeight = {40, '1x', 36}; outer.Padding = [0, 0, 0, 0];
            AppPage.hint(outer, ['ここで保存した設定は次回の起動にも反映します。Fit method・KL/MIビン数・実験計画のseed・炉内補間のRBF条件は、' ...
                'この画面だけで変更します。テーマと文字の大きさは保存するとすぐ反映し、それ以外は次の実行から反映します。表示中の結果や学習済みモデルの一覧は消えません。']);
            % Pro 版は ODBC の接続情報の欄（見出しを含めて ODBC_ROWS 行）を足す。
            rows = page.BASE_ROWS; if strcmp(app.Edition, 'pro'), rows = rows + page.ODBC_ROWS; end
            grid = uigridlayout(outer, [rows, 3], 'Scrollable', 'on'); grid.RowHeight = repmat({28}, 1, rows); grid.RowSpacing = 6;
            grid.ColumnWidth = {page.LABEL_WIDTH, page.FIELD_WIDTH, '1x'};
            page.heading(grid, '共通');
            page.label(grid, 'ファイルの保存先（最初に開くフォルダ）');
            row = uigridlayout(grid, [1, 2]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {'1x', 80};
            page.Fields.SaveFolder = uieditfield(row, 'text');
            uibutton(row, 'Text', '選択…', 'ButtonPushedFcn', @(~, ~) page.chooseFolder());
            page.note(grid, '');
            page.label(grid, 'カラーテーマ');
            page.Fields.Theme = uidropdown(grid, 'Items', page.THEMES); page.note(grid, '');
            page.label(grid, sprintf('文字の大きさ（%d〜%d ポイント）', page.FONT_SIZE_LIMITS(1), page.FONT_SIZE_LIMITS(2)));
            page.Fields.FontSize = uispinner(grid, 'Limits', page.FONT_SIZE_LIMITS, 'Step', 1, 'RoundFractionalValues', 'on');
            page.note(grid, '標準は12。見出し・グラフも同じ比率で変わります。');
            page.heading(grid, 'ガウス過程回帰（GPR）');
            page.label(grid, 'カーネルの初期値（APC・汎用回帰）');
            page.Fields.Kernel = uidropdown(grid, 'Items', constants.KERNELS); page.note(grid, '');
            page.label(grid, 'カーネルの初期値（Swing Curve）');
            % swingperiodic（周期カーネル）は Pro 版だけの選択肢。
            swing_kernels = constants.KERNELS; if strcmp(app.Edition, 'pro'), swing_kernels = constants.SWING_KERNELS; end
            page.Fields.SwingKernel = uidropdown(grid, 'Items', swing_kernels); page.note(grid, '');
            page.label(grid, 'Fit method（すべてのGPRに共通）');
            page.Fields.FitMethod = uidropdown(grid, 'Items', constants.FIT_METHODS);
            page.note(grid, 'exact が標準。sd / sr / fic は行数が多いときの近似です。');
            page.heading(grid, '評価とSHAP');
            page.label(grid, 'KL / 相互情報量のビン数（0＝自動）');
            page.Fields.Bins = page.integerField(grid, [0, page.MAX_BINS]); page.note(grid, '0、または2〜1000。全画面で同じ値を使います。');
            page.Fields.ShowPlots = uicheckbox(grid, 'Text', '学習時のSHAP計算・SHAPグラフ表示を初期状態でオンにする');
            page.Fields.ShowPlots.Layout.Column = [1, 3];
            page.heading(grid, '実験計画');
            page.label(grid, '因子数の初期値');
            page.Fields.Factors = page.integerField(grid, [1, page.MAX_FACTORS]); page.note(grid, '');
            runs_label = '実験数の初期値'; if strcmp(app.Edition, 'pro'), runs_label = '実験数の初期値（拡張では追加数）'; end
            page.label(grid, runs_label);
            page.Fields.Runs = page.integerField(grid, [1, page.MAX_RUNS]); page.note(grid, '');
            page.label(grid, '乱数seed');
            page.Fields.Seed = page.integerField(grid, [0, page.MAX_SEED]); page.note(grid, '同じseedなら同じ計画を再現できます。');
            page.heading(grid, '炉内補間');
            page.label(grid, 'RBFの幅（0＝自動）');
            page.Fields.RBFWidth = uieditfield(grid, 'numeric', 'Limits', [0, Inf], 'ValueDisplayFormat', '%.9g');
            page.note(grid, '0 は計測Slot間隔の中央値の2倍。単位はSlot。');
            page.label(grid, 'RBFの正則化');
            page.Fields.RBFRidge = uieditfield(grid, 'numeric', 'Limits', [limits.MinimumRBFRidge, limits.MaximumRBFRidge], 'ValueDisplayFormat', '%.9g');
            page.note(grid, sprintf('%g 〜 %g', limits.MinimumRBFRidge, limits.MaximumRBFRidge));
            if strcmp(app.Edition, 'pro'), page.buildOdbc(grid); end
            row = uigridlayout(outer, [1, 3]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {220, 220, '1x'};
            AppPage.primaryButton(row, '設定を保存して適用', @(~, ~) page.save());
            uibutton(row, 'Text', '初期値を画面に戻す（保存前）', 'ButtonPushedFcn', @(~, ~) page.fill(app_settings('defaults')));
            page.PathInfo = uilabel(row, 'Text', ['設定ファイル: ' app.SettingsPath], 'Interpreter', 'none');
            page.fill(app.Settings);
            page.message('値を変更したら「設定を保存して適用」を押してください。');
        end
        function fill(page, values)
            names = fieldnames(page.Fields);
            for index = 1:numel(names)
                field = page.Fields.(names{index}); value = values.(names{index});
                % 通常版で、Pro 版の設定（swingperiodic）が保存されていた場合は初期値に戻す。
                if any(strcmp(names{index}, {'Kernel', 'SwingKernel'})) && ~any(strcmp(field.Items, value)), value = page.App.Constants.DEFAULT_KERNEL; end
                field.Value = value;
            end
            page.clearOdbcTestStatus();
        end
        function setPassword(page, value)
            % パスワード欄に入れる（テストで使う。画面では伏せ字の欄に入れる）。
            if isempty(page.OdbcPassword), error('settings:proOnly', 'パスワードの欄は Pro 版だけにあります。'); end
            page.OdbcPassword.Data = char(string(value));
            page.clearOdbcTestStatus();
        end
        function save(page)
            try
                proposed = page.settings(); names = fieldnames(page.Fields);
                for index = 1:numel(names), proposed.(names{index}) = page.Fields.(names{index}).Value; end
                page.App.applySettings(proposed);
                % パスワードは設定ファイルに書かず、起動中だけ使う。
                if ~isempty(page.OdbcPassword), page.App.OdbcPassword = page.passwordValue(); end
                page.message('設定を保存して適用しました。次の実行から反映します。');
            catch err
                page.showError(err);
            end
        end
        function testOdbc(page)
            if isempty(page.OdbcTestButton) || strcmp(page.OdbcTestButton.Enable, 'off'), return; end
            button = page.OdbcTestButton;
            button.Enable = 'off';
            cleanup = onCleanup(@() page.enableOdbcTest(button));
            page.setState(page.OdbcTestStatus, '接続中…', false);
            drawnow nocallbacks;
            try
                proposed = struct('OdbcDsn', page.Fields.OdbcDsn.Value, 'OdbcUser', page.Fields.OdbcUser.Value, ...
                    'OdbcConnectionString', page.Fields.OdbcConnectionString.Value);
                connection = odbc_connection_string(proposed, page.passwordValue());
                seconds = min(page.Fields.OdbcTimeout.Value, page.ODBC_TEST_MAX_TIMEOUT);
                page.App.Services.OdbcConnect(connection, seconds);
                page.setState(page.OdbcTestStatus, '接続に成功しました', true);
            catch err
                page.setState(page.OdbcTestStatus, '接続できませんでした', false);
                % ドライバーが接続情報をエラーに含める場合があるため、そのまま表示しない。
                if ~any(strcmp(err.identifier, {'odbc:connection', 'odbc:password', 'odbc:unavailable'}))
                    err = MException('odbc:connect', ['データベースに接続できません。ODBC ドライバー、' ...
                        '接続先、ユーザー名・パスワードを確認してください。']);
                end
                page.showError(err);
            end
        end
    end
    methods (Access = private)
        function buildOdbc(page, grid)
            % データベース（ODBC）の接続情報（Pro 版）。SQL のウィンドウ（データの「ODBC（SQL）…」）で使う。
            page.heading(grid, 'データベース（ODBC。Pro版）');
            page.label(grid, 'データソース名（DSN）');
            page.Fields.OdbcDsn = uieditfield(grid, 'text'); page.note(grid, 'Windows の「ODBC データ ソース」で作った名前。');
            page.label(grid, 'ユーザー名');
            page.Fields.OdbcUser = uieditfield(grid, 'text'); page.note(grid, 'Windows 認証の DSN では空欄。');
            page.label(grid, 'パスワード（保存しません）');
            page.OdbcPassword = uihtml(grid, 'HTMLSource', fullfile(fileparts(mfilename('fullpath')), 'password_field.html'));
            page.OdbcPassword.Data = page.App.OdbcPassword;
            page.note(grid, '「設定を保存して適用」で、アプリを閉じるまで使います。');
            page.label(grid, '接続文字列（DSN の代わり。任意）');
            page.Fields.OdbcConnectionString = uieditfield(grid, 'text', 'Tooltip', ...
                '例：Driver={ODBC Driver 18 for SQL Server};Server=サーバー名;Database=DB名;Trusted_Connection=Yes。パスワードは入れず、上の欄に入れます。');
            page.note(grid, '入れたときは DSN・ユーザー名より優先します。');
            page.label(grid, sprintf('受け取る最大の行数（1〜%d）', page.ODBC_MAX_ROWS));
            page.Fields.OdbcMaxRows = page.integerField(grid, [1, page.ODBC_MAX_ROWS]); page.note(grid, '');
            page.label(grid, sprintf('待つ時間の上限（秒。1〜%d）', page.ODBC_MAX_TIMEOUT));
            page.Fields.OdbcTimeout = page.integerField(grid, [1, page.ODBC_MAX_TIMEOUT]); page.note(grid, '');
            page.OdbcTestButton = uibutton(grid, 'Text', '接続テスト', 'ButtonPushedFcn', @(~, ~) page.testOdbc());
            page.note(grid, sprintf('入力中の値で接続を試します（待ち時間の設定は最大 %d 秒）。', page.ODBC_TEST_MAX_TIMEOUT));
            page.OdbcTestStatus = AppPage.stateLabel(grid);
            clear_result = @(~, ~) page.clearOdbcTestStatus();
            page.Fields.OdbcDsn.ValueChangedFcn = clear_result;
            page.Fields.OdbcUser.ValueChangedFcn = clear_result;
            page.Fields.OdbcConnectionString.ValueChangedFcn = clear_result;
            page.Fields.OdbcTimeout.ValueChangedFcn = clear_result;
            page.OdbcPassword.DataChangedFcn = clear_result;
        end
        function clearOdbcTestStatus(page)
            if ~isempty(page.OdbcTestStatus), page.setState(page.OdbcTestStatus, '', false); end
        end
        function enableOdbcTest(~, button)
            if isvalid(button), button.Enable = 'on'; end
        end
        function value = passwordValue(page)
            value = page.OdbcPassword.Data;
            if ~(ischar(value) || isstring(value)), value = ''; end
            value = char(value);
        end
        function chooseFolder(page)
            folder = uigetdir(page.Fields.SaveFolder.Value, 'ファイルの保存先');
            figure(page.App.Window);
            if ~isequal(folder, 0), page.Fields.SaveFolder.Value = folder; end
        end
        function heading(~, grid, text)
            label = uilabel(grid, 'Text', text, 'FontWeight', 'bold', 'VerticalAlignment', 'bottom'); label.Layout.Column = [1, 3];
        end
        function label(~, grid, text)
            uilabel(grid, 'Text', text);
        end
        function note(~, grid, text)
            uilabel(grid, 'Text', text);
        end
        function field = integerField(~, grid, limits)
            field = uieditfield(grid, 'numeric', 'Limits', limits, 'RoundFractionalValues', 'on', 'ValueDisplayFormat', '%.0f');  % 100000 を 1e+05 と出さない
        end
    end
end
