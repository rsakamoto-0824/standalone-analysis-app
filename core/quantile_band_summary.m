function summary = quantile_band_summary(actual, predictions, taus, labels)
% 分位点回帰の複数のモデルを重ねたときの要約（予測の範囲の確かめ）。
%   actual      実測（n 行）
%   predictions 予測（n 行 × モデル数。予測のない行は NaN）
%   taus        モデルごとの分位点 τ、labels はモデルの名前（string）
% 戻り値：τ の小さい順に、モデルごとの「実測が予測以下の割合」（τ に近いほど良い）とピンボール損失、
%         最後の行に、最小と最大の τ のモデルの間（予測の範囲）に実測が入る割合と、その目安（最大τ − 最小τ）。
% 予測の範囲の行は、上下の線が入れ替わる行（最小τ の予測 > 最大τ の予測）の数も数える（分位点の交差）。
actual = double(actual(:)); taus = double(taus(:)); labels = string(labels(:));
if size(predictions, 1) ~= numel(actual) || size(predictions, 2) ~= numel(taus) || numel(labels) ~= numel(taus)
    error('quantile_band:shape', '実測・予測・分位点・名前の数を一致させてください。');
end
[taus, order] = sort(taus); predictions = predictions(:, order); labels = labels(order);
count = numel(taus); share = NaN(count, 1); loss = NaN(count, 1); rows = zeros(count, 1);
for index = 1:count
    valid = isfinite(predictions(:, index)); rows(index) = sum(valid);
    share(index) = mean(actual(valid) <= predictions(valid, index));
    loss(index) = ProcessRegressionModel.pinballLoss(actual(valid), predictions(valid, index), taus(index));
end
summary = table(labels, taus, share, NaN(count, 1), loss, rows, strings(count, 1), ...
    'VariableNames', {'モデル', 'tau', '実測が予測以下の割合', '実測が範囲に入る割合', 'ピンボール損失', '行数', '備考'});
if count >= 2
    valid = all(isfinite(predictions(:, [1, end])), 2);
    lower = predictions(valid, 1); upper = predictions(valid, end);
    inside = actual(valid) >= min(lower, upper) & actual(valid) <= max(lower, upper);
    crossed = sum(lower > upper);
    note = sprintf('目安は %.3g（最大τ − 最小τ）。下の線が上の線を超えた行 %d', taus(end) - taus(1), crossed);
    summary = [summary; table(sprintf("予測の範囲（τ=%g〜%g）", taus(1), taus(end)), NaN, NaN, mean(inside), NaN, sum(valid), string(note), ...
        'VariableNames', summary.Properties.VariableNames)];
end
end
