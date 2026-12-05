function text = odbc_result_summary(source)
% 分析画面に出す取得情報。欠損処理・解析に使う件数とは別に表示する。
info = odbc_result_metadata(source);
text = '';
if isempty(info), return; end
state = '打ち切りなし';
if info.Truncated, state = '打ち切りあり'; end
text = sprintf('ODBC 取得 %d 行・上限 %d 行（%s）', info.Rows, info.MaxRows, state);
end
