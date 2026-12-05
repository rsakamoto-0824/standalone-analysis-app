function entry = reusable_table_entry(page_title, name, data)
% 利用元と表の大きさを、受け取り側で確認するための表示名にする。
if istable(data)
    [rows, columns] = size(data);
    columns = columns + ~isempty(data.Properties.RowNames);
else
    [rows, columns] = size(data.Cells);
end
title_text = sprintf('%s / %s', page_title, name);
entry = struct('Label', sprintf('%s（%d行 × %d列）', title_text, rows, columns), 'Name', title_text, 'Data', data);
end
