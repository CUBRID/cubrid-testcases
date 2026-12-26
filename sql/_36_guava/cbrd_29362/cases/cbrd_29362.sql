/**
 *  This test case verifies CBRD-29362: fixed costs of a plain scan and of an INSERT with VALUES
 *
 *  A scan with no filter, aggregate or computed column does not build a batch plan any more, and an INSERT does not
 *  copy the strings of a VALUES row for its constraint check. Neither may change a result.
 *
 *  Coverage:
 *    Case 1: plain columns of a small table, an empty one and one of many pages, output or read through a derived table
 *    Case 2: the same scans under a hash join, UNION ALL and CREATE TABLE AS
 *    Case 3: rows of strings of each type, in one VALUES list and in turn with NULL
 *    Case 4: a NOT NULL column that gets NULL in the second row of the list, and the rows that stay
 *    Case 5: values that are computed or cast, one too long for its column, and a prepared INSERT run with other values
 *    Case 6: ON DUPLICATE KEY UPDATE, REPLACE and a trigger, which read the values after the check
 */

drop table if exists t_five, t_empty, t_many, t_ins, t_log, t_copy;
create table t_five (a int, b varchar(20), c char(5));
insert into t_five values (1, 'one', 'c1'), (2, 'two', 'c2'), (3, null, 'c3'), (4, '', null), (5, 'five', 'c5');
create table t_empty (a int, b varchar(20));
create table t_many (id int, v varchar(200));
insert into t_many select rownum, repeat ('m', 100 + mod (rownum, 100)) from db_class a, db_class b limit 2000;


evaluate 'Case 1: a scan of plain columns';
select * from t_five order by a, b, c;
select count(*) as cnt, sum (x.a) as s, count (x.b) as b_cnt, min (x.c) as mn from (select /*+ no_merge */ a, b, c from t_five) x;
select * from t_empty;
select count(*) as cnt, sum (x.id) as s, sum (length (x.v)) as len from (select /*+ no_merge */ id, v from t_many) x;


evaluate 'Case 2: the scan inside other blocks';
select /*+ ordered use_hash */ x.a, y.b from t_five x, t_five y where x.a = y.a order by 1, 2;
select a, b from t_five union all select a, b from t_empty union all select a, b from t_five order by 1, 2;
create table t_copy as select a, b, c from t_five;
select count(*) as cnt, count (b) as b_cnt, count (c) as c_cnt from t_copy;


evaluate 'Case 3: the strings of a VALUES list';
create table t_ins (id int primary key, v varchar(1000) not null, c char(10), n nchar varying(10), b bit varying(80), s set of varchar(10));
insert into t_ins values (1, 'first', 'c', 'n1', X'0a0b', {'x', 'y'}), (2, 'a second and longer value', null, null, null, null), (3, '', 'char ten..', 'n3', X'ff', {}), (4, repeat ('z', 900), 'c4', 'n4', X'00', {'z'});
select id, length (v) as len, substring (v, 1, 8) as head, c, n, b, s from t_ins order by id;


-- Cases 4 to 6 work on the rows that Case 3 inserted
evaluate 'Case 4: rows that are refused; result = error -631 for NULL, -225 for a column with no value, -670 for a duplicate key';
insert into t_ins (id, v) values (5, 'five'), (6, null), (7, 'seven');
select count(*) as cnt from t_ins;
insert into t_ins (id) values (8);
insert into t_ins (id, v) values (9, 'nine'), (9, 'nine again');
select id, substring (v, 1, 10) as v from t_ins where id > 4 order by id;


evaluate 'Case 5: computed values and a prepared INSERT; result = error -494 for a value too long, -631 for NULL in the third run';
insert into t_ins (id, v, c) values (10, concat ('ten', '-', 10), upper ('abc')), (11, 11, 12.5), (12, trim ('  twelve '), (select b from t_five where a = 1));
insert into t_ins (id, v, c) values (13, 'thirteen', 'longer than ten');
prepare st from 'insert into t_ins (id, v, c) values (?, ?, ?), (? + 100, ?, ?)';
execute st using 20, 'p20', 'x', 20, 'p120', 'y';
execute st using 21, 'a longer value of the second run', null, 21, 121, 122;
execute st using 22, null, 'z', 22, 'p122', 'z';
deallocate prepare st;
select id, v, c from t_ins where id >= 10 order by id;


-- ids 1 and 2, which ON DUPLICATE KEY UPDATE and REPLACE meet, are rows of Case 3
evaluate 'Case 6: readers of the values after the check';
insert into t_ins (id, v) values (1, 'dup'), (30, 'thirty') on duplicate key update v = concat (v, ' ', id);
replace into t_ins (id, v) values (2, 'replaced'), (31, 'thirty one');
create table t_log (id int, v varchar(1000));
create trigger tr_ins before insert on t_ins execute insert into t_log values (new.id, new.v);
insert into t_ins (id, v) values (40, 'forty'), (41, 'forty one, longer');
drop trigger tr_ins;
select id, v from t_ins where id in (1, 2) or id between 30 and 99 order by id;
select id, v from t_log order by id;


drop table if exists t_five, t_empty, t_many, t_ins, t_log, t_copy;
