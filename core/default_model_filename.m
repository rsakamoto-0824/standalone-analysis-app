function name = default_model_filename(kind, target, condition)
switch kind
    case 'apc', name = 'Train_Model.mat';
    case 'swing', name = 'SwingCurve_Model.mat';
    case 'generic', name = 'GenericGPR_Model.mat';
    case 'regression', name = 'GenericRegression_Model.mat';
    case 'furnace', name = 'FurnaceInterpolation_Model.mat';
    otherwise, error('default_model_filename:kind', '保存対象の学習機能を指定してください。');
end
if nargin > 1 && ~isempty(target)
    [~, stem] = fileparts(name); name = [stem '_' matlab.lang.makeValidName(char(target)) '.mat'];
end
if nargin > 2 && ~isempty(condition.Loss) && strcmp(condition.Loss.Type, 'quantile')
    [~, stem] = fileparts(name);
    level = strrep(quantile_level_text(condition.Loss.Quantile), '.', 'p');
    name = sprintf('%s_%s_tau_%s.mat', stem, condition.Regressor, level);
end
end
