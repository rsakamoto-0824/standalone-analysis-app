function [data, report] = apply_missing_rules(data, rules)
% 読み込んだデータ（read_input_data の戻り値）の空欄（欠損値）を、列ごとの扱いで処理する。
%   rules：struct 配列。Name（列名）と Method（扱い）を持つ。扱いは次のどれか。
%     'keep'     そのまま（空欄のまま。学習で使う列なら、学習の確認で止まる）
%     'drop'     この列が空欄の行を除く（通常版・Pro 版）
%     'mean'     平均値で埋める（数値の列。Pro 版）
%     'median'   中央値で埋める（数値の列。Pro 版）
%     'mode'     最頻値（最も多い値）で埋める（文字の列も可。Pro 版）
%     'previous' 直前の行の値で埋める（先頭の空欄は直後の値。行の順。Pro 版）
%     'next'     直後の行の値で埋める（末尾の空欄は直前の値。行の順。Pro 版）
%     'linear'   前後の行の値から直線で補う（数値の列。行の順。先頭・末尾は最も近い値。Pro 版）
% 先に「行を除く」をすべて行い、残った行で埋める値を求める。
% 戻り値：data（処理したデータ。RowNumbers は元ファイルの行番号のまま）、report（列ごとの扱い・空欄の数・処理した数の表）。
% 埋めた値は推定であり、実測ではない（交差検証の評価にも埋めた値が入る）。
FILL_METHODS = {'mean', 'median', 'mode', 'previous', 'next', 'linear'};
NUMERIC_ONLY = {'mean', 'median', 'linear'};
ALL_METHODS = [{'keep', 'drop'}, FILL_METHODS];
if nargin < 2 || isempty(rules), rules = struct('Name', {}, 'Method', {}); end
count_rules = numel(rules); original_missing = zeros(count_rules, 1); handled = zeros(count_rules, 1);
% 1. 行を除く（どれかの「行を除く」の列が空欄の行）。
drop = false(size(data.Cells, 1), 1);
for index = 1:count_rules
    method = char(rules(index).Method);
    if ~ismember(method, ALL_METHODS), error('missing:method', '列「%s」の欠損値の扱いが不正です: %s', rules(index).Name, method); end
    if ismember(method, FILL_METHODS), require_pro_feature('欠損値の補間'); end
    missing = data_column(data, rules(index).Name).Missing; original_missing(index) = sum(missing);
    if strcmp(method, 'drop'), drop = drop | missing; handled(index) = sum(missing); end
end
data.Cells = data.Cells(~drop, :); data.RowNumbers = data.RowNumbers(~drop);
if isempty(data.Cells), error('missing:noRows', '欠損値を含む行を除くと、行が残りません。「行を除く」にする列を見直してください。'); end
% 2. 残った行で、列ごとに埋める。
for index = 1:count_rules
    name = char(rules(index).Name); method = char(rules(index).Method);
    if ismember(method, FILL_METHODS)
        column = data_column(data, name); position = find(strcmp(data.Headers, name), 1);
        missing = column.Missing; handled(index) = sum(missing);
        if handled(index) > 0
            if all(missing), error('missing:allMissing', '列「%s」はすべて空欄のため、埋める値を決められません。', name); end
            if ismember(method, NUMERIC_ONLY) && ~column.IsNumeric
                error('missing:numericOnly', '列「%s」は文字を含むため、平均値・中央値・直線での補間は使えません。最頻値・直前・直後の値を選んでください。', name);
            end
            data.Cells(missing, position) = fillValues(data.Cells(:, position), column, method);
        end
    end
end
% 処理した数：「行を除く」はこの列が空欄だった行の数（ほかの列と重なる行も数える）、埋める扱いは埋めた数。
report = table(string({rules.Name})', string({rules.Method})', original_missing, handled, ...
    'VariableNames', {'列', '扱い', '空欄の数', '処理した数'});
report.Properties.UserData = struct('DroppedRows', sum(drop), 'RemainingRows', size(data.Cells, 1));
end

function values = fillValues(cells, column, method)
% 空欄の行に入れる値（cell）。数値の列は double、文字の列は char。
missing = column.Missing; rows = find(missing); known = find(~missing);
switch method
    case 'mean', fill = repmat({mean(column.Numbers(known))}, numel(rows), 1);
    case 'median', fill = repmat({median(column.Numbers(known))}, numel(rows), 1);
    case 'mode'
        [labels, ~, group] = unique(column.Labels(known)); counts = accumarray(group, 1);
        [~, best] = max(counts); first = known(find(group == best, 1));
        fill = repmat(cells(first), numel(rows), 1);
    case {'previous', 'next'}
        % 直前（直後）の空欄でない行の値。見つからない端は反対側の値。
        fill = cell(numel(rows), 1);
        for index = 1:numel(rows)
            before = known(known < rows(index)); after = known(known > rows(index));
            if strcmp(method, 'previous')
                source = before; if isempty(source), source = after(1); else, source = source(end); end
            else
                source = after; if isempty(source), source = before(end); else, source = source(1); end
            end
            fill{index} = cells{source};
        end
    case 'linear'
        if numel(known) == 1
            estimate = repmat(column.Numbers(known), numel(rows), 1);
        else
            estimate = interp1(known, column.Numbers(known), rows, 'linear');
            outside = isnan(estimate);
            estimate(outside) = interp1(known, column.Numbers(known), rows(outside), 'nearest', 'extrap');
        end
        fill = num2cell(estimate);
end
values = fill;
end
