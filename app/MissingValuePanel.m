classdef MissingValuePanel < handle
    % 欠損値（空欄）の扱いを列ごとに選ぶ欄。学習画面の①の「欠損値の扱い」タブに置く。
    % 通常版は「そのまま」「この列が空欄の行を除く」、Pro 版はさらに平均値・中央値・最頻値・直前・直後の値・直線での補間を選べる。
    % 処理は apply_missing_rules で行う（学習・グラフ以外のデータの表示は元のまま）。
    properties (SetAccess = private)
        Table
        Summary
        IsPro = false
        Data = []
        ChangedFcn = []
    end
    properties (Constant)
        NAMES_STANDARD = {'そのまま', '行を除く'}
        CODES_STANDARD = {'keep', 'drop'}
        NAMES_PRO = {'そのまま', '行を除く', '平均値で埋める', '中央値で埋める', '最頻値で埋める', '直前の値で埋める', '直後の値で埋める', '直線で補間'}
        CODES_PRO = {'keep', 'drop', 'mean', 'median', 'mode', 'previous', 'next', 'linear'}
    end
    methods
        function panel = MissingValuePanel(parent, is_pro, changed)
            panel.IsPro = is_pro; if nargin >= 3, panel.ChangedFcn = changed; end
            grid = uigridlayout(parent, [4, 1]); grid.RowHeight = {44, 30, '1x', 40}; grid.Padding = [8, 6, 8, 6];
            text = '空欄（欠損値）のある列の扱いを選びます。「行を除く」にした列が空欄の行は、学習に使いません。';
            if is_pro
                text = [text '埋める扱いは、残った行の値から求めます（埋めた値は推定です。交差検証の評価にも入ります）。'];
            end
            AppPage.hint(grid, text);
            row = uigridlayout(grid, [1, 3]); row.Padding = [0, 0, 0, 0]; row.ColumnWidth = {260, 200, '1x'};
            uibutton(row, 'Text', '空欄のある列をすべて「行を除く」', 'ButtonPushedFcn', @(~, ~) panel.setAll('drop'));
            uibutton(row, 'Text', 'すべて「そのまま」に戻す', 'ButtonPushedFcn', @(~, ~) panel.setAll('keep'));
            uilabel(row, 'Text', '');
            names = panel.methodNames();
            panel.Table = uitable(grid, 'RowName', {}, 'ColumnName', {'列', '空欄の数', '種類', '扱い'}, ...
                'ColumnEditable', [false, false, false, true], 'ColumnFormat', {'char', 'numeric', 'char', names}, ...
                'ColumnWidth', {200, 80, 80, 180}, 'CellEditCallback', @(~, ~) panel.changed());
            panel.Summary = uilabel(grid, 'Text', 'データを開くと、空欄のある列を表示します。', 'WordWrap', 'on');
        end
        function setData(panel, data)
            % 開いたデータの列ごとの空欄の数を表示する。前のデータで選んだ扱いは、同じ名前の列に残す。
            previous = panel.rules(); panel.Data = data;
            rows = cell(numel(data.Headers), 4); names = panel.methodNames();
            for index = 1:numel(data.Headers)
                column = data_column(data, data.Headers{index});
                kind = '数値'; if ~column.IsNumeric, kind = '文字'; end
                method = names{1};
                kept = find(strcmp({previous.Name}, data.Headers{index}), 1);
                if ~isempty(kept), method = panel.nameOf(previous(kept).Method); end
                rows(index, :) = {data.Headers{index}, sum(column.Missing), kind, method};
            end
            panel.Table.Data = rows; panel.refreshSummary();
        end
        function rules = rules(panel)
            % 「そのまま」以外の扱いを選んだ列の一覧（apply_missing_rules に渡す形）。
            rules = struct('Name', {}, 'Method', {});
            if isempty(panel.Table) || isempty(panel.Table.Data), return; end
            data = panel.Table.Data;
            for index = 1:size(data, 1)
                code = panel.codeOf(data{index, 4});
                if ~strcmp(code, 'keep'), rules(end + 1) = struct('Name', data{index, 1}, 'Method', code); end %#ok<AGROW>
            end
        end
        function setRule(panel, name, method)
            % 列の扱いを指定する（テストや手順書の撮影で使う）。method は扱いのコード（'drop'・'mean' など）。
            position = find(strcmp(panel.Table.Data(:, 1), name), 1);
            if isempty(position), error('missing:column', '列「%s」がありません。', name); end
            if ~ismember(method, panel.methodCodes()), error('missing:method', 'この版では「%s」を選べません。', method); end
            panel.Table.Data{position, 4} = panel.nameOf(method); panel.changed();
        end
        function [processed, report] = apply(panel, data)
            % 選んだ扱いでデータを処理する。扱いを選んでいなければ、そのまま返す。
            rules = panel.rules(); report = table();
            if isempty(rules), processed = data; return; end
            [processed, report] = apply_missing_rules(data, rules);
        end
    end
    methods (Access = private)
        function setAll(panel, method)
            if isempty(panel.Table.Data), return; end
            for index = 1:size(panel.Table.Data, 1)
                if strcmp(method, 'keep') || panel.Table.Data{index, 2} > 0, panel.Table.Data{index, 4} = panel.nameOf(method); end
            end
            panel.changed();
        end
        function changed(panel)
            panel.refreshSummary();
            if ~isempty(panel.ChangedFcn), panel.ChangedFcn(); end
        end
        function refreshSummary(panel)
            if isempty(panel.Data) || isempty(panel.Table.Data)
                panel.Summary.Text = 'データを開くと、空欄のある列を表示します。'; return;
            end
            missing_columns = sum(cell2mat(panel.Table.Data(:, 2)) > 0);
            try
                [processed, report] = panel.apply(panel.Data);
                dropped = size(panel.Data.Cells, 1) - size(processed.Cells, 1); filled = 0;
                if ~isempty(report), filled = sum(report.("処理した数")(~strcmp(report.("扱い"), 'drop'))); end
                panel.Summary.Text = sprintf('空欄のある列 %d 列。いまの扱いで %d 行を除き、%d 個の空欄を埋めます（学習に使えるのは %d 行）。', ...
                    missing_columns, dropped, filled, size(processed.Cells, 1));
            catch err
                panel.Summary.Text = ['いまの扱いでは処理できません：' err.message];
            end
        end
        function names = methodNames(panel)
            names = panel.NAMES_STANDARD; if panel.IsPro, names = panel.NAMES_PRO; end
        end
        function codes = methodCodes(panel)
            codes = panel.CODES_STANDARD; if panel.IsPro, codes = panel.CODES_PRO; end
        end
        function name = nameOf(panel, code)
            name = panel.methodNames(); name = name{strcmp(panel.methodCodes(), code)};
        end
        function code = codeOf(panel, name)
            code = panel.methodCodes(); position = find(strcmp(panel.methodNames(), name), 1);
            if isempty(position), code = 'keep'; else, code = code{position}; end
        end
    end
end
