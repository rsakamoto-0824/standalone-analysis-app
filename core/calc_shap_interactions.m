function result = calc_shap_interactions(predictor, background, query, names, options)
% SHAP の2次の交互作用（Shapley interaction index、Lundberg ほか 2020）を、すべての部分集合で厳密に求める（Pro 版）。
%   predictor  予測の関数 predictor(X)（X は行 × 説明変数）
%   background 背景データ（学習データの行）。「説明変数を使わない」ときの値は、背景データの値で平均する（介入的な期待値）
%   query      SHAP を求める行
%   names      説明変数の名前
%   options    MaxBackground（背景データの行数の上限。超えたら乱数で選ぶ。既定 50）、Seed（既定 0）、
%              Progress（省略可。進捗の関数 Progress(done, total, stage)。行ごとに呼ぶ）
% 説明変数の集合 S の値 v(S) = 背景データで平均した予測（S の説明変数だけを query の値にする）とすると、
%   SHAP 値      φ_i  = Σ_{S⊆N\{i}} |S|!(M−|S|−1)!/M! × [v(S∪i) − v(S)]
%   交互作用     Φ_ij = Σ_{S⊆N\{i,j}} |S|!(M−|S|−2)!/(2(M−1)!) × [v(S∪ij) − v(S∪i) − v(S∪j) + v(S)]（i≠j、Φ_ij = Φ_ji）
%   主効果       Φ_ii = φ_i − Σ_{j≠i} Φ_ij
% すべての i, j の Φ の和は「予測 − 背景データの予測の平均」になる。組 (i, j) の交互作用の大きさは Φ_ij + Φ_ji = 2Φ_ij。
% 予測の回数は 行数 × 2^M × 背景データの行数（M は説明変数の数）のため、M は MAX_FEATURES 以下に限る。
% 戻り値：Values（行 × M × M の Φ）、Shap（行 × M の φ）、Base（背景データの予測の平均）、Prediction（予測）、
%         MeanAbs（M × M の平均 |Φ|）、Pairs（組ごとの表）、Names、BackgroundRows。
MAX_FEATURES = 10; CHUNK_ROWS = 50000; NOISE_RATIO = 1e-10;
if nargin < 5, options = struct(); end
defaults = struct('MaxBackground', 50, 'Seed', 0, 'Progress', []);
for name = fieldnames(options)', defaults.(name{1}) = options.(name{1}); end
options = defaults;
background = double(background); query = double(query); names = cellstr(string(names(:)'));
M = size(query, 2);
if M < 2, error('shap_interaction:features', 'SHAP の交互作用には、説明変数が2つ以上必要です。'); end
if M > MAX_FEATURES
    error('shap_interaction:features', 'SHAP の交互作用は、説明変数が%d個以下のときだけ計算できます（現在 %d個。計算量が 2^説明変数の数 で増えるため）。', MAX_FEATURES, M);
end
if size(background, 2) ~= M || numel(names) ~= M, error('shap_interaction:shape', '背景データ・SHAP を求める行・名前の説明変数の数を一致させてください。'); end
if isempty(query) || isempty(background), error('shap_interaction:rows', '背景データと SHAP を求める行が必要です。'); end
if size(background, 1) > options.MaxBackground
    stream = RandStream('twister', 'Seed', options.Seed);
    background = background(sort(randperm(stream, size(background, 1), options.MaxBackground)), :);
end
B = size(background, 1); masks = (0:2^M - 1)'; subsets = numel(masks);
member = bitand(masks, 2.^(0:M - 1)) > 0;  % 部分集合 × 説明変数
sizes = sum(member, 2);
weight_single = factorial(sizes) .* factorial(max(M - sizes - 1, 0)) / factorial(M);
weight_pair = factorial(sizes) .* factorial(max(M - sizes - 2, 0)) / (2 * factorial(M - 1));
replaced = logical(kron(double(member), ones(B, 1)));  % 予測する行（部分集合 × 背景）ごとに、query の値にする説明変数
rows = size(query, 1); values = zeros(rows, M, M); shap = zeros(rows, M); base = zeros(rows, 1); prediction = zeros(rows, 1);
for row = 1:rows
    if ~isempty(options.Progress), options.Progress(row - 1, rows, sprintf('SHAP の交互作用：%d / %d 行目', row, rows)); end
    inputs = repmat(background, subsets, 1); point = repmat(query(row, :), subsets * B, 1);
    inputs(replaced) = point(replaced);
    outputs = zeros(size(inputs, 1), 1);
    for first = 1:CHUNK_ROWS:size(inputs, 1)
        part = first:min(first + CHUNK_ROWS - 1, size(inputs, 1));
        chunk = predictor(inputs(part, :)); outputs(part) = double(chunk(:));
    end
    if any(~isfinite(outputs)), error('shap_interaction:prediction', 'モデルの予測値に数値でない値があります。'); end
    v = mean(reshape(outputs, B, subsets), 1)';  % 部分集合ごとの値
    base(row) = v(1); prediction(row) = v(end);
    for i = 1:M
        without = ~member(:, i);
        shap(row, i) = sum(weight_single(without) .* (v(masks(without) + 2^(i - 1) + 1) - v(without)));
    end
    for i = 1:M - 1
        for j = i + 1:M
            without = ~member(:, i) & ~member(:, j); s = masks(without);
            delta = v(s + 2^(i - 1) + 2^(j - 1) + 1) - v(s + 2^(i - 1) + 1) - v(s + 2^(j - 1) + 1) + v(s + 1);
            phi = sum(weight_pair(without) .* delta);
            values(row, i, j) = phi; values(row, j, i) = phi;
        end
    end
    for i = 1:M
        values(row, i, i) = shap(row, i) - (sum(values(row, i, :)) - values(row, i, i));
    end
end
if ~isempty(options.Progress), options.Progress(rows, rows, 'SHAP の交互作用：まとめています'); end
mean_abs = squeeze(mean(abs(values), 1)); if rows == 1, mean_abs = reshape(abs(values), M, M); end
% 計算の丸めで残るごく小さな値（交互作用のないモデルの 1e-17 など）は0として示す。
mean_abs(mean_abs < NOISE_RATIO * max(mean_abs(:))) = 0;
[first, second] = find(triu(true(M), 1));
pair_size = 2 * mean_abs(sub2ind([M, M], first, second));
pairs = table(string(names(first))', string(names(second))', pair_size, ...
    mean_abs(sub2ind([M, M], first, first)), mean_abs(sub2ind([M, M], second, second)), ...
    'VariableNames', {'説明変数1', '説明変数2', '交互作用の大きさ_2x平均abs', '説明変数1の主効果_平均abs', '説明変数2の主効果_平均abs'});
pairs = sortrows(pairs, 3, 'descend');
result = struct('Values', values, 'Shap', shap, 'Base', base, 'Prediction', prediction, 'MeanAbs', mean_abs, ...
    'Pairs', pairs, 'Names', {names}, 'BackgroundRows', B, 'Inputs', query);
end
