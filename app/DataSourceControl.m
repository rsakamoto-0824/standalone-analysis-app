classdef DataSourceControl < handle
    % Excel / CSV の選択、シート・ヘッダー行の指定、先頭行の表示をまとめた部品。
    % 入力ダイアログを何度も開かず、画面内でシートとヘッダー行を変更できる。
    % Pro 版では「ODBC（SQL）」のボタンで、SQL の結果もデータとして受け取れる（SqlQueryWindow）。
    properties (SetAccess = private)
        Grid
        OpenButton
        ReuseButton
        FileLabel
        Sheet
        HeaderRow
        Data = []
        Path = ''
        % ファイルを経由せず受け取ったときの名前。ファイルを開いたときは空。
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
            control.Grid = uigridlayout(parent, [2, 1]);
            control.Grid.RowHeight = {28, 28}; control.Grid.RowSpacing = 4;
            control.Grid.Padding = [0, 0, 0, 0];
            buttons = uigridlayout(control.Grid, [1, 3 + with_odbc]); buttons.Padding = [0, 0, 0, 0];
            buttons.ColumnSpacing = 4; buttons.ColumnWidth = {150, 116, '1x'};
            if with_odbc, buttons.ColumnWidth = {150, 102, 116, '1x'}; end
            control.OpenButton = uibutton(buttons, 'Text', button_text, 'ButtonPushedFcn', @(~, ~) control.choose());
            if with_odbc
                control.OdbcButton = uibutton(buttons, 'Text', 'ODBC（SQL）…', 'ButtonPushedFcn', @(~, ~) control.openQuery(), ...
                    'Tooltip', 'SQL を書いてデータベース（ODBC）から受け取ります（Pro版）。接続情報は「設定」で入れます。');
            end
            control.ReuseButton = uibutton(buttons, 'Text', 'アプリ内のデータ…', 'ButtonPushedFcn', @(~, ~) control.chooseReuse(), ...
                'Tooltip', '別の機能で開いたデータや結果の表を、ファイルに保存せず使います。');
            details = uigridlayout(control.Grid, [1, 5]); details.Padding = [0, 0, 0, 0];
            details.ColumnSpacing = 4; details.ColumnWidth = {38, 86, 73, 54, '1x'};
            uilabel(details, 'Text', 'シート', 'HorizontalAlignment', 'right');
            control.Sheet = uidropdown(details, 'Items', {'(ファイル未選択)'}, 'Enable', 'off', ...
                'ValueChangedFcn', @(~, ~) control.reload());
            uilabel(details, 'Text', 'ヘッダー行', 'HorizontalAlignment', 'right');
            control.HeaderRow = uieditfield(details, 'numeric', 'Value', 1, 'Limits', [1, 1e6], ...
                'RoundFractionalValues', 'on', 'Enable', 'off', 'ValueChangedFcn', @(~, ~) control.reload(), ...
                'Tooltip', '列名が書かれている行の番号です。');
            control.FileLabel = uilabel(details, 'Text', control.NO_FILE_TEXT, 'Interpreter', 'none');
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
            control.acceptInMemory(data, data.FileName, '(ODBC)');
        end
        function chooseReuse(control)
            try
                entries = control.Owner.App.reusableTables(control.Owner);
                if isempty(entries)
                    control.Owner.App.alert('別の機能でデータを開くか、出力できる結果の表を作成してください。', 'アプリ内のデータ', 'info');
                    return;
                end
                [index, selected] = listdlg('ListString', {entries.Label}, 'SelectionMode', 'single', ...
                    'Name', 'アプリ内のデータ', 'PromptString', 'この機能の入力に使う表を選んでください。', 'ListSize', [560, 280]);
                if selected, control.reuse(entries(index)); end
            catch err
                control.Owner.showError(err);
            end
        end
        function reuse(control, entry)
            % 画面で選んだ他機能の表を受け取る。入力元の表は書き換えない。
            data = entry.Data;
            if istable(data), data = result_table_to_input(data, entry.Name); end
            control.acceptInMemory(data, entry.Name, '(アプリ内)');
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
        function acceptInMemory(control, data, name, kind)
            control.Updating = true; restore = onCleanup(@() control.finishUpdate());
            set(control.Sheet, 'Items', {kind}, 'Value', kind, 'Enable', 'off');
            control.HeaderRow.Enable = 'off';
            clear restore;
            control.Path = ''; control.SourceName = name;
            control.accept(data);
        end
        function data = read(control, path, sheet, header_row)
            if strcmp(sheet, '(CSV)'), sheet = 1; end
            data = control.Reader(path, sheet, header_row);
        end
        function accept(control, data)
            control.Data = data;
            label = sprintf('%s（%d行 × %d列）', control.fileName(), size(data.Cells, 1), numel(data.Headers));
            odbc_note = odbc_result_summary(data);
            if ~isempty(odbc_note), label = [odbc_note ' / ' label]; end
            control.FileLabel.Text = label;
            control.FileLabel.Tooltip = strtrim(sprintf('%s\n%s', label, control.Path));
            if ~isempty(control.PreviewTable), control.showPreview(); end
            if ~isempty(control.LoadedFcn), control.LoadedFcn(data); end
            if ~isempty(odbc_note), control.Owner.message(odbc_note); end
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
