classdef TestPathCharts < matlab.unittest.TestCase
    % 経路ごとの可視化（Parallel Sets・Sankey Diagram・Alluvial Diagram）の配置。2026-12-03 から通常版でも使う。
    methods (TestClassSetup)
        function paths(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root)); setup_paths();
        end
    end
    methods (Test)
        function flowColorsByCategoryAndNumber(testCase)
            groups=[1,1;1,2;2,2;2,2;1,1;2,1]; values=[1;2;3;4;5;6];
            for style={'sets','sankey','alluvial'}
                category=category_flow_layout(groups,[2,2],style{1},struct('Mode','category','Values',[1;2;1;2;1;2]));
                testCase.verifyEqual(sum(category.Ribbons.Count(category.Ribbons.Column==1)),6,style{1});
                testCase.verifyTrue(all(ismember(category.Ribbons.Color,[1,2])),style{1});
                numeric=category_flow_layout(groups,[2,2],style{1},struct('Mode','numeric','Values',values));
                testCase.verifyTrue(all(isnan(numeric.Ribbons.Color)) && all(isfinite(numeric.Ribbons.Value)),style{1});
                % 1→1 の帯（行1と5）の平均は3。
                first=numeric.Ribbons(numeric.Ribbons.FromLevel==1 & numeric.Ribbons.ToLevel==1,:);
                testCase.verifyEqual(first.Value,3,style{1});
            end
        end
        function flowLayoutsKeepCountsAndStacking(testCase)
            groups=[1,1;1,2;2,2;2,2;1,1];
            for style={'sets','sankey','alluvial'}
                layout=category_flow_layout(groups,[2,2],style{1});
                for column=1:2
                    ribbons=layout.Ribbons(layout.Ribbons.Column==1,:); side={'FromLevel','ToLevel'};
                    totals=accumarray(ribbons.(side{column}),ribbons.Count,[2,1]);
                    testCase.verifyEqual(totals,layout.Nodes.Count(layout.Nodes.Column==column),style{1});
                end
                testCase.verifyLessThanOrEqual(max(layout.Nodes.Top),1+1e-12);
                testCase.verifyEqual(layout.Ribbons.LeftTop-layout.Ribbons.LeftBottom,layout.Ribbons.RightTop-layout.Ribbons.RightBottom,'AbsTol',1e-12);
            end
        end
        function alluvialOrderingReducesCrossings(testCase)
            % Alluvial は各層の中の帯を隣の列の水準の順に並べるため、2列目→3列目の帯の交差が Parallel Sets より少ない。
            rng(8); groups=[randi(4,300,1),randi(3,300,1),randi(3,300,1)];
            sets=category_flow_layout(groups,[4,3,3],'sets'); alluvial=category_flow_layout(groups,[4,3,3],'alluvial');
            testCase.verifyEqual(alluvial.Style,'alluvial');
            testCase.verifyEqual(alluvial.Nodes,sets.Nodes);
            testCase.verifyLessThan(TestPathCharts.crossings(alluvial,2),TestPathCharts.crossings(sets,2));
            % 帯の合計は層の件数と一致し、同じ帯は左右で同じ太さ。
            ribbons=alluvial.Ribbons(alluvial.Ribbons.Column==2,:);
            testCase.verifyEqual(accumarray(ribbons.ToLevel,ribbons.Count,[3,1]),alluvial.Nodes.Count(alluvial.Nodes.Column==3));
            testCase.verifyError(@()category_flow_layout(groups,[4,3,3],'river'),'flow:style');
        end
    end
    methods (Static)
        function count=crossings(layout,column)
            % 左の列 column から右の列への帯のうち、左右で上下が入れ替わる組の数。
            r=layout.Ribbons(layout.Ribbons.Column==column,:); count=0;
            for i=1:height(r)
                count=count+sum((r.LeftBottom(i)<r.LeftBottom)~=(r.RightBottom(i)<r.RightBottom));
            end
            count=count/2;
        end
    end
end
