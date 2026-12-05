function levels = parse_quantile_levels(input)
% 分位点を入力欄の文字列または数値から読み取り、指定された順に返す。
limits = ProcessRegressionModel.QUANTILE_LIMITS;
if ischar(input) || (isstring(input) && isscalar(input) && ~ismissing(input))
    text = strtrim(char(input));
    if isempty(text) || ~isempty(regexp(text, '(^,)|(,\s*,)|(,$)', 'once'))
        invalidLevels(limits);
    end
    input = str2double(regexp(text, '[\s,]+', 'split'));
end
if ~isnumeric(input) || ~isreal(input) || isempty(input) || ~isvector(input) || ...
        any(~isfinite(input(:)) | input(:) < limits(1) | input(:) > limits(2))
    invalidLevels(limits);
end
levels = reshape(double(input), 1, []);
if numel(unique(levels)) ~= numel(levels)
    error('modeling:duplicateQuantile', '同じ分位点が複数指定されています。それぞれ異なる値を入力してください。');
end
end

function invalidLevels(limits)
error('modeling:quantileLevels', '分位点は %g〜%g の数をカンマか空白で区切って入力してください（例：0.1, 0.5, 0.9）。', ...
    limits(1), limits(2));
end
