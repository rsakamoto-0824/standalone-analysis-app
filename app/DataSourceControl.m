classdef DataSourceControl < handle
    % Excel / CSV の選択、シート・ヘッダー行の指定、先頭行の表示をまとめた部品。
    % 入力ダイアログを何度も開かず、画面内でシートとヘッダー行を変更できる。
    % Pro 版では「ODBC（SQL）」のボタンで、SQL の結果もデータとして受け取れる（SqlQueryWindow）。
    properties (SetAccess = private)
        Grid
        OpenButton
        FileLabel
        Sheet
        HeaderRow
        Data = []
        Path = ''
        % ODBC の結果を受け取ったときの名前（「ODBC: データソース名」）。ファイルを開いたときは空。
        SourceName = ''
        OdbcButton = []
        QueryWindow = []
    end
    properties
        LoadedFcn = []
        PreviewTable = []
    end
    properties (Access = private)
        Owner
        Reader
        Updating = false
    end
    properties (Constant)
        PREVIEW_ROWS = 100
        NO_FILE_TEXT = '入力ファイル未選択'
        FILE_FILTER = {'*.xlsx;*.csv', 'Excel / CSV（*.xlsx, *.csv）'}
    end
    methods
        function control = DataSourceControl(owner, parent, reader, button_text)
            if nargin < 3 || isempty(reader), reader = @read_input_data; end
            if nargin < 4, button_text = 'Excel / CSV を開く'; end
            control.Owner = owner; control.Reader = reader;
            % ODBC のボタンは、Pro 版で、普通の Excel / CSV の読み取り（read_input_data）を使う画面だけに出す（炉内補間は除く）。
            with_odbc = strcmp(owner.App.Edition, 'pro') && isequal(func2str(reader), 'read_input_data');
            widths = {150, '1x', 90, 70}; shift = 0;
            if with_odbc, widths = {150, 130, '1x', 90, 70}; shift = 1; end
            control.Grid = uigridlayout(parent, [2, numel(widths)]);
            control.Grid.RowHeight = {30, 30}; control.Grid.ColumnWidth = widths;
            control.Grid.Padding = [0, 0, 0, 0];
            control.OpenButton = uibutton(control.Grid, 'Text', button_text, 'ButtonPushedFcn', @(~, ~) control.choose());
            if with_odbc
                control.OdbcButton = uibutton(control.Grid, 'Text', 'ODBC（SQL）…', 'ButtonPushedFcn', @(~, ~) control.openQuery(), ...
                    'Tooltip', 'SQL を書いてデータベース（ODBC）から受け取ります（Pro版）。接続情報は「設定」で入れます。');
            end
            control.FileLabel = uilabel(control.Grid, 'Text', control.NO_FILE_TEXT);
            control.FileLabel.Layout.Column = [2 + shift, 4 + shift];
            label = uilabel(control.Grid, 'Text', 'シート', 'HorizontalAlignment', 'right');
            label.Layout.Row = 2; label.Layout.Column = 1;
            control.Sheet = uidropdown(control.Grid, 'Items', {'(ファイル未選択)'}, 'Enable', 'off', ...
                'ValueChangedFcn', @(~, ~) control.reload());
            control.Sheet.Layout.Row = 2; control.Sheet.Layout.Column = 2;
            if shift > 0, control.Sheet.Layout.Column = [2, 2 + shift]; end  % 列の範囲は増える配列でないと設定できない
            label = uilabel(control.Grid, 'Text', 'ヘッダー行', 'HorizontalAlignment', 'right');
            label.Layout.Row = 2; label.Layout.Column = 3 + shift;
            control.HeaderRow = uieditfield(control.Grid, 'numeric', 'Value', 1, 'Limits', [1, 1e6], ...
                'RoundFractionalValues', 'on', 'Enable', 'off', 'ValueChangedFcn', @(~, ~) control.reload(), ...
                'Tooltip', '列名が書かれている行の番号です。');
            control.HeaderRow.Layout.Row = 2; control.HeaderRow.Layout.Column = 4 + shift;
        end
        function choose(control)
            path = control.Owner.App.chooseOpenFile(control.FILE_FILTER, '入力ファイルを選択');
            if isempty(path), return; end
            control.open(path);
        end
        function succeeded = open(control, path, sheet, header_row)
            % 画面のボタンとテストの両方から使う読込みの入口。
            if nargin < 3, sheet = ''; end
            if nargin < 4, header_row = 1; end
            succeeded = false;
            try
                [~, ~, extension] = fileparts(path);
                sheets = {'(CSV)'};
                if strcmpi(extension, '.xlsx')
                    % sheetnames は配布版で止まることがあったため、自前の読み取りでシート名を得る。
                    [~, sheets] = read_xlsx_cells(path);
                    if isempty(sheet), sheet = sheets{1}; end
                    if ~any(strcmp(sheets, sheet)), error('DataSourceControl:sheet', 'シート「%s」が見つかりません。', sheet); end
                else
                    sheet = sheets{1};
                end
                data = control.read(path, sheet, header_row);
                control.Updating = true; restore = onCleanup(@() control.finishUpdate());
                set(control.Sheet, 'Items', sheets, 'Value', sheet, 'Enable', matlab.lang.OnOffSwitchState(numel(sheets) > 1));
                control.HeaderRow.Value = header_row; control.HeaderRow.Enable = 'on';
                clear restore;
                control.Path = path; control.SourceName = ''; control.accept(data);
                succeeded = true;
            catch err
                control.Owner.showError(err);
            end
        end
        function reload(control)
            if control.Updating || isempty(control.Path), return; end
            try
                control.accept(control.read(control.Path, control.Sheet.Value, control.HeaderRow.Value));
            catch err
                control.Owner.showError(err);
            end
        end
        function openQuery(control)
            % SQL のウィンドウを開く（Pro 版）。結果を「このデータを使う」で受け取ると acceptQuery が呼ばれる。
            try
                require_pro_feature('ODBC のクエリ');
                if ~isempty(control.QueryWindow) && isvalid(control.QueryWindow), figure(control.QueryWindow.Window); return; end
                control.QueryWindow = SqlQueryWindow(control.Owner.App, @(data) control.acceptQuery(data));
            catch err
                control.Owner.showError(err);
            end
        end
        function acceptQuery(control, data)
            % SQL の結果をデータとして受け取る。シート・ヘッダー行はないため、選べないようにする。
            control.Updating = true; restore = onCleanup(@() control.finishUpdate());
            set(control.Sheet, 'Items', {'(ODBC)'}, 'Value', '(ODBC)', 'Enable', 'off'); control.HeaderRow.Enable = 'off';
            clear restore;
            control.Path = ''; control.SourceName = data.FileName; control.accept(data);
        end
        function clear(control)
            control.Data = []; control.Path = ''; control.SourceName = ''; control.FileLabel.Text = control.NO_FILE_TEXT;
            set(control.Sheet, 'Items', {'(ファイル未選択)'}, 'Enable', 'off'); control.HeaderRow.Enable = 'off';
            if ~isempty(control.PreviewTable), control.PreviewTable.Data = table(); end
        end
        function name = fileName(control)
            name = control.SourceName;
            if isempty(control.Path), return; end
            [~, base, extension] = fileparts(control.Path); name = [base extension];
        end
    end
    methods (Access = private)
        function finishUpdate(control)
            control.Updating = false;
        end
        function data = read(control, path, sheet, header_row)
            if strcmp(sheet, '(CSV)'), sheet = 1; end
            data = control.Reader(path, sheet, header_row);
        end
        function accept(control, data)
            control.Data = data;
            control.FileLabel.Text = sprintf('%s（%d行 × %d列）', control.fileName(), size(data.Cells, 1), numel(data.Headers));
            control.FileLabel.Tooltip = control.Path;
            if ~isempty(control.PreviewTable), control.showPreview(); end
            if ~isempty(control.LoadedFcn), control.LoadedFcn(data); end
        end
        function showPreview(control)
            cells = control.Data.Cells(1:min(control.PREVIEW_ROWS, size(control.Data.Cells, 1)), :);
            for index = 1:numel(cells)
                value = cells{index};
                if isempty(value) || (isscalar(value) && ismissing(value))
                    cells{index} = '';
                elseif ~(ischar(value) || (isnumeric(value) && isscalar(value)) || (islogical(value) && isscalar(value)))
                    cells{index} = char(string(value));
                end
            end
            control.PreviewTable.Data = cells; control.PreviewTable.ColumnName = control.Data.Headers;
        end
    end
end
