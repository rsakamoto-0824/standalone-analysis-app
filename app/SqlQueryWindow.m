classdef SqlQueryWindow < handle
    % SQL を書いて ODBC で実行し、結果をデータとして受け取る別のウィンドウ（Pro 版）。
    % 接続情報は「設定」の ODBC の欄（パスワードは起動中だけ持つ）を使う。SQL の入力欄は予約語などに色を付ける（sql_editor.html）。
    % 実行は App.Services.Query（既定は run_odbc_query。テストでは代わりの関数）で行う。
    properties (SetAccess = private)
        Window
        Editor
        RunButton
        UseButton
        Status
        Preview
        Result = []
        Sql = ''
    end
    properties (Access = private)
        App
        AcceptFcn
        LastRun = 0
    end
    properties (Constant)
        WINDOW_POSITION = [120, 120, 980, 660]
        PREVIEW_ROWS = 100
        EDITOR_FILE = 'sql_editor.html'
    end
    methods
        function window = SqlQueryWindow(app, accept_fcn)
            window.App = app; window.AcceptFcn = accept_fcn;
            window.Window = uifigure('Name', 'SQL を実行（ODBC・Pro版）', 'Position', window.WINDOW_POSITION);
            grid = uigridlayout(window.Window, [5, 1]); grid.RowHeight = {44, '1.2x', 36, 24, '1x'};
            settings = app.Settings;
            AppPage.hint(grid, sprintf(['「設定」の ODBC の接続情報（%s）で接続し、SQL の結果をデータとして受け取ります。' ...
                'Ctrl+Enter でも実行できます。受け取るのは最大 %d 行です（設定で変えられます）。データを読むだけの SELECT を使ってください。'], ...
                window.sourceLabel(), settings.OdbcMaxRows));
            window.Editor = uihtml(grid, 'HTMLSource', fullfile(fileparts(mfilename('fullpath')), window.EDITOR_FILE), ...
                'DataChangedFcn', @(~, ~) window.editorChanged());
            window.Editor.Data = struct('Sql', '', 'RunRequest', 0);
            row = uigridlayout(grid, [1, 4]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {160, 200, '1x', 100};
            window.RunButton = AppPage.primaryButton(row, '実行（Ctrl+Enter）', @(~, ~) window.run());
            window.UseButton = uibutton(row, 'Text', 'このデータを使う', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) window.useData(), ...
                'Tooltip', '受け取った結果を、Excel / CSV を開いたときと同じように、この画面のデータとして使います。');
            uilabel(row, 'Text', '');
            uibutton(row, 'Text', '閉じる', 'ButtonPushedFcn', @(~, ~) delete(window));
            window.Status = uilabel(grid, 'Text', 'SQL を入れて「実行」を押してください。', 'Interpreter', 'none');
            window.Preview = uitable(grid, 'RowName', 'numbered');
        end
        function delete(window)
            if ~isempty(window.Window) && isvalid(window.Window), delete(window.Window); end
        end
        function setSql(window, text)
            % SQL を入れる（テストや手順書の撮影で使う）。入力欄にも写す。
            window.Sql = char(string(text)); window.Editor.Data = struct('Sql', window.Sql, 'RunRequest', window.LastRun);
        end
        function run(window)
            % SQL を実行し、結果を表で見せる。失敗したら理由を知らせる（接続文字列・パスワードは出さない）。
            dialog = [];
            try
                require_pro_feature('ODBC のクエリ');
                if isempty(strtrim(window.Sql)), error('odbc:sql', 'SQL を入れてください。'); end
                settings = window.App.Settings;
                connection = odbc_connection_string(settings, window.App.OdbcPassword);
                dialog = uiprogressdlg(window.Window, 'Title', 'SQL を実行', 'Message', 'データベースに問い合わせています。', 'Indeterminate', 'on');
                drawnow;
                result = window.App.Services.Query(connection, window.Sql, settings.OdbcMaxRows, settings.OdbcTimeout);
                data = query_result_to_data(result.Headers, result.Cells, ['ODBC: ' window.sourceLabel()]);
                window.closeDialog(dialog);
                window.Result = data; window.UseButton.Enable = 'on';
                window.showPreview(data);
                note = ''; if isfield(result, 'Truncated') && result.Truncated, note = sprintf('（最大 %d 行で打ち切りました）', settings.OdbcMaxRows); end
                window.Status.Text = sprintf('%d 行 × %d 列を受け取りました%s。「このデータを使う」で画面のデータにします。', ...
                    size(data.Cells, 1), numel(data.Headers), note);
            catch err
                window.closeDialog(dialog);
                window.Status.Text = ['エラー: ' err.message];
                window.alert(err.message);
            end
        end
        function useData(window)
            if isempty(window.Result), return; end
            window.AcceptFcn(window.Result); delete(window);
        end
    end
    methods (Access = private)
        function editorChanged(window)
            % 入力欄の SQL を受け取る。Ctrl+Enter（RunRequest が増えたとき）なら実行する。
            data = window.Editor.Data;
            if ~isstruct(data) || ~isfield(data, 'Sql'), return; end
            window.Sql = char(string(data.Sql));
            if isfield(data, 'RunRequest') && double(data.RunRequest) > window.LastRun
                window.LastRun = double(data.RunRequest); window.run();
            end
        end
        function showPreview(window, data)
            cells = data.Cells(1:min(window.PREVIEW_ROWS, size(data.Cells, 1)), :);
            for index = 1:numel(cells)
                if isscalar(cells{index}) && ~ischar(cells{index}) && ismissing(cells{index}), cells{index} = ''; end
            end
            window.Preview.Data = cells; window.Preview.ColumnName = data.Headers;
        end
        function text = sourceLabel(window)
            % 画面に出す接続先の名前（パスワードを含む接続文字列は出さない）。
            text = window.App.Settings.OdbcDsn; if isempty(text), text = '接続文字列'; end
        end
        function alert(window, text)
            if ~isempty(window.App.AlertFcn), window.App.AlertFcn(text, 'SQL を実行できませんでした', 'error'); return; end
            uialert(window.Window, text, 'SQL を実行できませんでした', 'Icon', 'error');
        end
        function closeDialog(~, dialog)
            if ~isempty(dialog) && isvalid(dialog), close(dialog); end
        end
    end
end
