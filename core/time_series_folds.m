function fold_id = time_series_folds(order, folds)
% 時系列の交差検証（前の行で学習し、後の行で評価する。forward chaining / 拡大する窓）の分割。
% 行を order の小さい順（同じ値は行の順）に並べ、分割数＋1 個の続いた区間に分ける。
% 分割 k は「区間 1〜k の行で学習し、区間 k+1 の行で評価する」。fold_id は区間の番号−1（0〜folds）。
% fold_id が 0 の行（最初の区間）は学習だけに使い、評価（未使用行の予測）はない。
% 学習の行は fold_id < k、評価の行は fold_id == k。
order = double(order(:)); rows = numel(order);
if any(~isfinite(order)), error('time_series_folds:order', '時系列の順の列に、空欄・数値でない値があります。'); end
blocks = folds + 1;
if rows < 2 * blocks
    error('time_series_folds:tooFewRows', '時系列の交差検証には、（分割数＋1）の2倍以上の行が必要です（分割数 %d、現在 %d行）。', folds, rows);
end
[~, sorted] = sort(order);  % sort は安定（同じ値は行の順）
block = floor((0:rows - 1)' * blocks / rows) + 1;
fold_id = zeros(rows, 1); fold_id(sorted) = block - 1;
end
