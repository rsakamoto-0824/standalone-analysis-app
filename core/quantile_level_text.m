function text = quantile_level_text(level)
% 入力された異なる分位点を、表示名と保存ファイル名の両方で区別する。
text = sprintf('%.15g', level);
if str2double(text) ~= level
    text = sprintf('%.17g', level);
end
end
