/**
 *  This test case verifies CBRD-28791: [Regression] SEMI / ANTI JOIN with JSON_TABLE as its
 *  inner table fails with "Column of the SEMI/ANTI JOIN inner table cannot be referenced"
 *
 *  A column of a SEMI / ANTI JOIN inner table may be read only in the ON condition of that
 *  join, and since CBRD-27602 the check also looks inside the derived tables of the FROM
 *  clause. It looked inside the derived table of the inner itself too, where the names in the
 *  COLUMNS clause of a JSON_TABLE define its columns, and so it refused every SEMI or ANTI
 *  JOIN whose inner is a JSON_TABLE. The fix skips the inner itself. Such a join now runs in
 *  SELECT, UPDATE and DELETE, and a derived table after it that reads its column is still
 *  refused.
 *
 *  Coverage:
 *    Case 1:  SELECT with a JSON_TABLE as the SEMI and ANTI JOIN inner runs
 *    Case 2:  a derived table after the JSON_TABLE inner that reads its column is refused,
 *             and the same derived table reading the outer table runs
 *    Case 3:  UPDATE with a JSON_TABLE as the SEMI and ANTI JOIN inner runs
 *    Case 4:  DELETE with a JSON_TABLE as the SEMI and ANTI JOIN inner runs
 */

drop table if exists t1;

create table t1 (c1 int, c2 int);
insert into t1 values (1, 0), (2, 0), (3, 0);


evaluate 'Case 1: SELECT with a JSON_TABLE as the SEMI and ANTI JOIN inner runs';
select t1.c1 from t1 semi join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1 order by t1.c1;
select t1.c1 from t1 anti join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1;


evaluate 'Case 2: a derived table after the JSON_TABLE inner that reads its column is refused, and the same derived table reading the outer table runs';
select t1.c1 from t1 semi join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1, (select t2.c1 as c2 from db_root) as t3 order by t1.c1;
select t1.c1 from t1 anti join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1, (select t2.c1 as c2 from db_root) as t3 order by t1.c1;
select t1.c1 from t1 semi join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1, (select t1.c1 as c2 from db_root) as t3 order by t1.c1;


evaluate 'Case 3: UPDATE with a JSON_TABLE as the SEMI and ANTI JOIN inner runs';
update t1 semi join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1 set t1.c2 = 10;
update t1 anti join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1 set t1.c2 = 20;
select c1, c2 from t1 order by c1;


evaluate 'Case 4: DELETE with a JSON_TABLE as the SEMI and ANTI JOIN inner runs';
delete t1 from t1 anti join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1;
select c1, c2 from t1 order by c1;
delete t1 from t1 semi join json_table ('[1, 3, 3]', '$[*]' columns (c1 int path '$')) as t2 on t1.c1 = t2.c1;
select count(*) as cnt from t1;


drop table t1;
