/**
 *  This test case verifies CBRD-27617: ORDER BY, GROUP BY and function indexes ignore the letter case
 *  of string literals and return wrong results
 *
 *  The compiler matched expressions by comparing their printed text without regard to letter case,
 *  so two expressions that differ only in the case of a string literal, such as DATE_FORMAT with
 *  the format %m and with %M, were taken for one expression. ORDER BY then sorted by another select
 *  list column, GROUP BY returned the group key, analytic functions sorted by another column, and
 *  a function index on one expression served a predicate on the other. The fix compares printed
 *  expressions with letter case ignored outside string literals and kept inside them.
 *
 *  A JSON literal and a session variable name used to print a quote as it is, so the end of a
 *  literal was found at the wrong place, and a session variable named by a keyword printed without
 *  brackets, so a trigger action that used it failed to compile. They now print the way the parser
 *  reads them back.
 *
 *  The cases put the two spellings side by side and print the values, so a build without the fix
 *  prints other rows, other orders, or no error. Plans show which function index a query uses.
 *
 *  Coverage:
 *    Case 1:  ORDER BY the month number while the select list shows the month name
 *    Case 2:  running total of an analytic function ordered by the month number
 *    Case 3:  GROUP BY the month number while the select list shows the month name
 *    Case 4:  a function index on the 24-hour value does not serve a predicate on the 12-hour value
 *    Case 5:  ORDER BY an expression whose literal differs in case from a select list column
 *    Case 6:  DISTINCT, UNION and GROUP_CONCAT refuse an ORDER BY expression that is not in the list
 *    Case 7:  ORDER BY of a UNION whose empty operand is folded away
 *    Case 8:  analytic PARTITION BY and a position in OVER name the right expression
 *    Case 9:  GROUP BY one spelling, select and ORDER BY the other
 *    Case 10: with both function indexes, each predicate takes its own index and ranges stay apart
 *    Case 11: a covering read of one function index does not return the key for the other expression
 *    Case 12: ORDER BY and an analytic sort are not skipped on the index of the other expression
 *    Case 13: HAVING on the 12-hour value next to an unused 24-hour function index
 *    Case 14: UPDATE and DELETE pick their rows by their own expression
 *    Case 15: a view stores the ORDER BY expression, not a select list position
 *    Case 16: a name that holds a quote, next to literals that differ in case
 *    Case 17: expressions that differ only in the case of names and keywords still match
 *    Case 18: literals that differ in case but mean the same are now different expressions
 *    Case 19: a JSON literal that holds a quote, next to literals that differ in case
 *    Case 20: a session variable whose name holds a quote or is a keyword, in expressions and trigger actions
 */

drop view if exists v_month_order, v_month_total, v_json_quote, v_json_long;
drop table if exists t_sales, t_log, t_log_both, t_str, t_str_idx, t_quote, t_json, t_json_default, t_trig;

create table t_sales (month_start date, amount int);
insert into t_sales values (date '2026-01-01', 100), (date '2026-02-01', 200), (date '2026-03-01', 300), (date '2026-04-01', 400);

create table t_log (id int, ts datetime);
insert into t_log values (1, datetime '2026-10-13 03:10:00'), (2, datetime '2026-10-13 03:40:00'), (3, datetime '2026-10-13 15:05:00'), (4, datetime '2026-10-13 15:50:00'), (5, datetime '2026-10-13 09:00:00');

-- the same rows as t_log with a function index on each of the two spellings
create table t_log_both (id int, ts datetime);
insert into t_log_both select id, ts from t_log;
create index i_both_upper on t_log_both (date_format (ts, '%H'));
create index i_both_lower on t_log_both (date_format (ts, '%h'));

-- instr (s, 'a') and instr (s, 'A') differ on every row
create table t_str (id int, s varchar(10));
insert into t_str values (1, 'aA'), (2, 'xaxA'), (3, 'Axxa'), (4, 'xxA');

create table t_str_idx (id int, s varchar(10));
insert into t_str_idx select id, s from t_str;
create index i_str_lower on t_str_idx (instr (s, 'a'));

create table t_quote (id int, "a'b" varchar(10));
insert into t_quote select id, s from t_str;


evaluate 'Case 1: ORDER BY the month number while the select list shows the month name';
select date_format (month_start, '%M') as month_name, amount from t_sales order by date_format (month_start, '%m');
select date_format (month_start, '%M') as month_name, amount from t_sales order by date_format (month_start, '%m') desc limit 1;


evaluate 'Case 2: running total of an analytic function ordered by the month number';
select date_format (month_start, '%M') as month_name, amount, sum (amount) over (order by date_format (month_start, '%m')) as running_total from t_sales order by month_start;
select date_format (month_start, '%M') as mn, date_format (month_start, '%m') as mm, sum (amount) over (order by 2) as running_total from t_sales order by month_start;


evaluate 'Case 3: GROUP BY the month number while the select list shows the month name';
select date_format (month_start, '%M') as month_name, sum (amount) as total from t_sales group by date_format (month_start, '%m') order by 2;


evaluate 'Case 4: a function index on the 24-hour value does not serve a predicate on the 12-hour value';
create index i_log_upper on t_log (date_format (ts, '%H'));
--@queryplan
select id from t_log where date_format (ts, '%h') = '03' order by id;
--@queryplan
select id from t_log where date_format (ts, '%H') = '15' order by id;
select id from t_log where date_format (ts, '%h') in ('03', '04') order by id;
select (select count (*) from t_log b where date_format (b.ts, '%h') = date_format (a.ts, '%H')) as c from t_log a order by a.id;


evaluate 'Case 5: ORDER BY an expression whose literal differs in case from a select list column';
select id, instr (s, 'A') from t_str order by instr (s, 'a');
select id, instr (s, 'A') from t_str order by instr (s, 'a') desc;
select t_str.*, instr (s, 'A') from t_str order by instr (s, 'a');
select x.id from (select id, instr (s, 'A') as p from t_str order by instr (s, 'a') limit 1) x;
select id, instr (concat (s, 'b'), 'A') from t_str order by instr (concat (s, 'b'), 'a');


evaluate 'Case 6: DISTINCT, UNION and GROUP_CONCAT refuse an ORDER BY expression that is not in the list; result = errors';
select distinct instr (s, 'A') from t_str order by instr (s, 'a');
select distinct concat (s, 'it''s') from t_str order by concat (s, 'IT''S');
select instr (s, 'A') from t_str union select instr (s, 'A') from t_str order by instr (s, 'a');
select group_concat (instr (s, 'A') order by instr (s, 'a')) from t_str;


evaluate 'Case 7: ORDER BY of a UNION whose empty operand is folded away';
select instr (s, 'A') from t_str union all select instr (s, 'A') from t_str where 1 = 0 order by instr (s, 'a');
select instr (s, 'A') from t_str union select instr (s, 'A') from t_str where 1 = 0 order by instr (s, 'a');


evaluate 'Case 8: analytic PARTITION BY and a position in OVER name the right expression';
select id, instr (s, 'A'), row_number () over (order by instr (s, 'a')) from t_str order by id;
select id, mod (instr (s, 'A'), 2), sum (id) over (partition by mod (instr (s, 'a'), 2)) from t_str order by id;


evaluate 'Case 9: GROUP BY one spelling, select and ORDER BY the other';
select date_format (month_start, '%m') as mm, sum (amount) as total from t_sales group by date_format (month_start, '%m') order by date_format (month_start, '%M');
select instr (s, 'A') as x, count (*) as n from t_str group by instr (s, 'a') order by 1;


evaluate 'Case 10: with both function indexes, each predicate takes its own index and ranges stay apart';
--@queryplan
select id from t_log_both where date_format (ts, '%h') = '03' order by id;
--@queryplan
select id from t_log_both where date_format (ts, '%H') = '15' order by id;
select id from t_log_both where date_format (ts, '%H') = '15' and date_format (ts, '%h') = '03' order by id;
select id from t_log_both where date_format (ts, '%H') = '03' or date_format (ts, '%h') = '03' order by id;


evaluate 'Case 11: a covering read of one function index does not return the key for the other expression';
--@queryplan
select instr (s, 'A'), instr (s, 'a') from t_str_idx where instr (s, 'a') >= 0 using index i_str_lower(+) order by 2 desc;
--@queryplan
select date_format (ts, '%H'), date_format (ts, '%h') from t_log_both where date_format (ts, '%h') = '03' using index i_both_lower(+) order by 1, 2;


evaluate 'Case 12: ORDER BY and an analytic sort are not skipped on the index of the other expression';
--@queryplan
select date_format (ts, '%h') as h from t_log where date_format (ts, '%H') > '00' order by date_format (ts, '%h') desc;
--@queryplan
select id, rank () over (order by date_format (ts, '%h')) as rk from t_log where date_format (ts, '%H') > '00' order by id;
--@queryplan
select date_format (ts, '%h') from t_log_both where date_format (ts, '%H') >= '00' order by date_format (ts, '%h');


evaluate 'Case 13: HAVING on the 12-hour value next to an unused 24-hour function index';
-- i_log_upper was created in Case 4
select date_format (ts, '%H') x from t_log group by date_format (ts, '%H') having date_format (ts, '%h') = '03' order by 1;


evaluate 'Case 14: UPDATE and DELETE pick their rows by their own expression';
update t_str_idx set id = id + 10 where instr (s, 'A') = 2;
select id, s from t_str_idx order by id;
delete from t_str_idx where instr (s, 'A') = 4;
select id, s from t_str_idx order by id;


evaluate 'Case 15: a view stores the ORDER BY expression, not a select list position';
create view v_month_order as select date_format (month_start, '%M') as mn, amount from t_sales order by date_format (month_start, '%m');
show create view v_month_order;
select * from v_month_order;
create view v_month_total as select date_format (month_start, '%M') as mn, sum (amount) over (order by date_format (month_start, '%m')) as rt from t_sales;
show create view v_month_total;
select mn, rt from v_month_total order by rt;


evaluate 'Case 16: a name that holds a quote, next to literals that differ in case';
select id, instr ("a'b", 'A') from t_quote order by instr ("a'b", 'a');
select distinct instr ("a'b", 'A') from t_quote order by instr ("a'b", 'a');
select id, instr ("a'b", 'A') from t_quote order by instr ("A'B", 'A');


evaluate 'Case 17: expressions that differ only in the case of names and keywords still match';
select distinct instr (s, 'A') from t_str order by INSTR (S, 'A');
select distinct concat (s, 'it''s') from t_str order by CONCAT (S, 'it''s');
select distinct concat (s, N'x') from t_str order by concat (s, n'x');
select instr (s, 'a') as x, count (*) as n from t_str group by INSTR (S, 'a') order by 1;
select id, instr (s, 'A') as "It's" from t_str order by "IT'S";
-- t_str_idx holds the rows that Case 14 left
--@queryplan
select id from t_str_idx where INSTR (S, 'a') = 1 order by id;


evaluate 'Case 18: literals that differ in case but mean the same are now different expressions; result = errors, then equal values';
select distinct to_char (month_start, 'yyyy') from t_sales order by to_char (month_start, 'YYYY');
select to_char (month_start, 'yyyy') from t_sales union select to_char (month_start, 'yyyy') from t_sales order by to_char (month_start, 'YYYY');
select to_char (month_start, 'mm') from t_sales order by to_char (month_start, 'MM');


evaluate 'Case 19: a JSON literal that holds a quote, next to literals that differ in case';
-- f holds the JSON path so that the JSON literal of the second query is not folded away
create table t_json (id int, d date, f varchar(10));
insert into t_json values (1, date '2020-01-15', '$.f'), (2, date '2020-02-15', '$.f'), (3, date '2020-03-15', '$.f'), (4, date '2020-04-15', '$.f'), (5, date '2020-08-15', '$.f');
select id, concat (json_unquote (json_extract (json '{"k":"it''s"}', '$.k')), date_format (d, '%M')) x from t_json order by concat (json_unquote (json_extract (json '{"k":"it''s"}', '$.k')), date_format (d, '%m'));
select id, date_format (d, json_unquote (json_extract (json '{"q":"it''s","f":"%M"}', f))) x from t_json order by date_format (d, json_unquote (json_extract (json '{"q":"it''s","f":"%m"}', f)));
create view v_json_quote as select id, date_format (d, json_unquote (json_extract (json '{"q":"it''s","f":"%M"}', f))) x from t_json order by date_format (d, json_unquote (json_extract (json '{"q":"it''s","f":"%m"}', f)));
show create view v_json_quote;
select id, x from v_json_quote;
-- the JSON text is longer than the 254 bytes after which a printed string literal is split
create view v_json_long as select id, json_length (json '{"a":"it''s 0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789","b":"0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789","c":"0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789 it''s"}') n from t_json where id = 1;
show create view v_json_long;
select id, n from v_json_long;
create table t_json_default (id int, j json default json '{"k":"it''s"}');
show create table t_json_default;
insert into t_json_default (id) values (1);
select id, j from t_json_default;


evaluate 'Case 20: a session variable whose name holds a quote, next to literals that differ in case';
set @[it's] = 'x';
select id, concat (@[it's], date_format (d, '%M')) x from t_json order by concat (@[it's], date_format (d, '%m'));
prepare st from 'select id, concat (@[it''s], date_format (d, ''%M'')) x from t_json order by concat (@[it''s], date_format (d, ''%m''))';
execute st;
deallocate prepare st;
select @[it's], @[it's] := 'y' from db_root;
drop variable @[it's];
create table t_trig (id int, k varchar(10), s varchar(10));
set @[order] = 'o', @[json] = 'j', @[value] = 'v', @[force] = 'f', @[rlike] = 'r', @[comment] = 'c', @[it's] = 'q';
select id, concat (@[order], date_format (d, '%M')) x from t_json order by concat (@[order], date_format (d, '%m'));
create trigger trg_27617_order after insert on t_trig if obj.k = 'order' execute update t_trig set s = @[order] where id = obj.id;
create trigger trg_27617_json after insert on t_trig if obj.k = 'json' execute update t_trig set s = @[json] where id = obj.id;
create trigger trg_27617_value after insert on t_trig if obj.k = 'value' execute update t_trig set s = (@[value] := 'w') where id = obj.id;
create trigger trg_27617_force after insert on t_trig if obj.k = 'force' execute update t_trig set s = @[force] where id = obj.id;
create trigger trg_27617_rlike after insert on t_trig if obj.k = 'rlike' execute update t_trig set s = @[rlike] where id = obj.id;
create trigger trg_27617_comment after insert on t_trig if obj.k = 'comment' execute update t_trig set s = @[comment] where id = obj.id;
create trigger trg_27617_quote after insert on t_trig if obj.k = 'quote' execute update t_trig set s = @[it's] where id = obj.id;
select name, action_definition from _db_trigger where name like 'trg_27617%' order by name;
insert into t_trig values (1, 'order', null), (2, 'json', null), (3, 'value', null), (4, 'force', null), (5, 'rlike', null), (6, 'comment', null), (7, 'quote', null);
select id, k, s from t_trig order by id;
select @[value], @[order], @[json], @[force] from db_root;
drop trigger trg_27617_order, trg_27617_json, trg_27617_value, trg_27617_force, trg_27617_rlike, trg_27617_comment, trg_27617_quote;
drop variable @[order], @[json], @[value], @[force], @[rlike], @[comment], @[it's];


drop view v_month_order, v_month_total, v_json_quote, v_json_long;
drop table t_sales, t_log, t_log_both, t_str, t_str_idx, t_quote, t_json, t_json_default, t_trig;
