/**
 *  This test case verifies CBRD-27386: Correlated subquery cost is overestimated because sarg filter
 *  selectivity is ignored (regression of CBRD-26403)
 *
 *  CBRD-26403 made the cost of a correlated subquery in a WHERE sarg "subquery cost x scan_rows" (all
 *  rows of an sscan, the heap rows of an iscan). A term containing a subquery is placed in the
 *  if-predicate (plan_generation.c, is_normal_access_term ()), which is evaluated only for the rows that
 *  passed the access predicate, so the sscan was charged NCARD subquery executions and an iscan on a
 *  poor index only NCARD x sel. With a subquery, a poor index then looked cheaper than a full scan.
 *  The fix (qo_plan_subquery_eval_rows ()) multiplies the subquery cost by the rows that reach the
 *  subquery term: scan_rows x sel(access predicate terms) x sel(if-predicate terms evaluated before it).
 *
 *  Data: sq_big 20,000 rows (about 200 pages). flag = 1 for 99% of the rows (i_sq_big_flag, a poor
 *  index), cat has 100 values (i_sq_big_cat, 200 rows per value), txt is unique and not indexed.
 *  sq_child 20,000 rows, one per sq_big row (i_sq_child_big, covering for count(*)). sq_small 100 rows
 *  whose a_id hits sq_big.id.
 *  Before the fix, Cases 2, 5 to 9 and 12 took an iscan on i_sq_big_flag, Case 11 drove the join
 *  from sq_small with an iscan on i_sq_big_cat, and Cases 14 and 16 drove the join from sq_child. The plans
 *  print through the queryplan directive, the plan of the EXECUTE of Case 8 through its trace, and the
 *  costs, which CTP masks, are not checked.
 *  No case uses a recompile hint: no two statements whose plans a case checks have the same text, and
 *  the tables are created again on every run. The EXECUTE of Case 8 runs the plan of its PREPARE.
 *
 *  Coverage:
 *    Case 1:  control without a subquery - flag = 1 AND txt = .. scans sq_big sequentially
 *    Case 2:  the same predicate plus a correlated count(*) subquery keeps the sscan of Case 1
 *    Case 3:  a selective index plus the subquery keeps the iscan on i_sq_big_cat
 *    Case 4:  RND-2640 shape - sq_small drives an idx-join into sq_big (plan kept only, the plan
 *             does not change even when the subquery cost is forced to 0)
 *    Case 5:  a column compared with a scalar subquery keeps the sscan of Case 1
 *    Case 6:  two correlated subqueries on one scan keep the sscan of Case 1
 *    Case 7:  the predicate of Case 2 over a derived table keeps the sscan of Case 1
 *    Case 8:  the predicate of Case 2 with the txt value bound through PREPARE and EXECUTE keeps the
 *             sscan of Case 1
 *    Case 9:  UPDATE with the predicate of Case 2 keeps the sscan, and the update is rolled back
 *    Case 10: control join without a subquery - sq_big drives the join to sq_small
 *    Case 11: the join of Case 10 plus a correlated subquery on sq_big keeps the plan of Case 10
 *    Case 12: DELETE with the predicate of Case 2 keeps the sscan, and the delete is rolled back
 *    Case 13: control join with an OR of two flag = 1 conjuncts and no subquery - sq_big drives the
 *             join to sq_child
 *    Case 14: the join of Case 13 plus a correlated subquery on sq_big keeps the plan of Case 13
 *    Case 15: control join with the txt terms inside the OR and no subquery - the restriction
 *             derived from the OR is the only selective one on sq_big, and sq_big drives the join
 *    Case 16: the join of Case 15 plus a correlated subquery on sq_big keeps the plan of Case 15
 */
drop table if exists sq_small, sq_child, sq_big, sq_d;

create table sq_d (n int primary key);
insert into sq_d values (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);

create table sq_big (id int primary key, flag int, cat int, txt varchar(50));
create index i_sq_big_flag on sq_big (flag);
create index i_sq_big_cat on sq_big (cat);
create table sq_child (id int primary key, big_id int, v int);
create index i_sq_child_big on sq_child (big_id);
create table sq_small (id int primary key, a_id int, z int);

-- sq_big: 20,000 rows, flag 1 for 99%, cat 100 values, txt unique
insert into sq_big
select x.id,
       case when mod (x.id, 100) = 0 then 0 else 1 end,
       mod (x.id, 100),
       concat ('txt_', cast (x.id as varchar))
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n + 10000 * f.n as id
      from sq_d a, sq_d b, sq_d c, sq_d e, sq_d f where f.n < 2) x;

-- sq_child: 20,000 rows, exactly one child per sq_big row
insert into sq_child
select x.id, x.id, mod (x.id, 7)
from (select a.n + 10 * b.n + 100 * c.n + 1000 * e.n + 10000 * f.n as id
      from sq_d a, sq_d b, sq_d c, sq_d e, sq_d f where f.n < 2) x;

-- sq_small: 100 rows, a_id = 100 * id (all hit sq_big.id)
insert into sq_small
select x.id, 100 * x.id, mod (x.id, 3)
from (select a.n + 10 * b.n as id from sq_d a, sq_d b) x;

update statistics on sq_big, sq_child, sq_small with fullscan;

select count(*) from sq_big;
select count(*) from sq_big where flag = 1;
select count(*) from sq_child;
select count(*) from sq_small;

evaluate 'Case 1: control without subquery: flag = 1 AND txt = .. -> sscan sq_big';
--@queryplan
select b.id from sq_big b where b.flag = 1 and b.txt = 'txt_12345';

-- the regression is an iscan on i_sq_big_flag (99% of the table through the index): the old formula charged
-- the sscan 20,000 subquery executions and the iscan only the rows of the index range
evaluate 'Case 2: with correlated subquery: still sscan sq_big (regression = iscan on i_sq_big_flag)';
--@queryplan
select b.id from sq_big b
where b.flag = 1 and b.txt = 'txt_12345'
  and (select count(*) from sq_child c where c.big_id = b.id) > 0;

-- 200 heap rows through i_sq_big_cat, and the subquery is charged for at most one row: the fix must not push
-- a selective index scan to an sscan
evaluate 'Case 3: selective index + subquery: iscan on i_sq_big_cat';
--@queryplan
select b.id from sq_big b
where b.cat = 45 and b.txt = 'txt_12345'
  and (select count(*) from sq_child c where c.big_id = b.id) > 0;

-- sq_small.a_id has no index, so the join cost alone keeps sq_small as the outer table
evaluate 'Case 4: subquery-only sarg on sq_big joined with sq_small: idx-join, outer sscan sq_small, inner iscan sq_big';
--@queryplan
select count(*)
from sq_big b, sq_small s
where s.a_id = b.id
  and (select count(*) from sq_child c where c.big_id = b.id) > 0;

-- the child of 12345 has v = 4, so the row of Case 1 matches
evaluate 'Case 5: column = scalar subquery with the predicate of Case 1: still sscan sq_big';
--@queryplan
select b.id, b.cat from sq_big b
where b.flag = 1 and b.txt = 'txt_12345'
  and b.cat = (select max (c.v) + 41 from sq_child c where c.big_id = b.id);

-- the subquery terms are evaluated in the order of qo_term_is_evaluated_before (), not the written order:
-- the sq_small term (= 0) is estimated as more selective and comes first, so the sq_child subquery is charged only for
-- the rows that pass it. That cost is checked by the shell TC cbrd_26403, and this case checks only that
-- the scan stays sscan with two subqueries
evaluate 'Case 6: two correlated subqueries with the predicate of Case 1: still sscan sq_big';
--@queryplan
select b.id from sq_big b
where b.flag = 1 and b.txt = 'txt_12345'
  and (select count(*) from sq_child c where c.big_id = b.id) > 0
  and (select count(*) from sq_small s where s.a_id = b.id) = 0;

-- the derived table is merged, so its subquery term and the outer flag and txt terms meet on one scan of sq_big
evaluate 'Case 7: the predicate of Case 2 split over a derived table: still sscan sq_big';
--@queryplan
select v.id
from (select b.id, b.flag, b.txt from sq_big b
      where (select count(*) from sq_child c where c.big_id = b.id) > 0) v
where v.flag = 1 and v.txt = 'txt_12345';

evaluate 'Case 8: the predicate of Case 2 with txt bound by PREPARE and EXECUTE: still sscan sq_big';
prepare q_txt from 'select b.id from sq_big b where b.flag = 1 and b.txt = ? and (select count(*) from sq_child c where c.big_id = b.id) > 0';
set trace on;
execute q_txt using 'txt_12345';
show trace;
set trace off;
deallocate prepare q_txt;

-- Cases 9 and 12 change sq_big inside a transaction and roll it back, so the later cases read the setup data
autocommit off;

evaluate 'Case 9: UPDATE with the predicate of Case 2: still sscan sq_big, one row updated and rolled back';
--@queryplan
update sq_big b set b.txt = 'txt_moved'
where b.flag = 1 and b.txt = 'txt_12345'
  and (select count(*) from sq_child c where c.big_id = b.id) > 0;
select id, txt from sq_big where id = 12345;
rollback;
select id, txt from sq_big where id = 12345;

autocommit on;

-- cat of 12345 is 45, so the row of sq_small with id 45 joins it
evaluate 'Case 10: control join without subquery: sq_big b with flag = 1 AND txt = .. drives, sq_small inner';
--@queryplan
select s.id, b.id from sq_small s, sq_big b
where s.id = b.cat and b.flag = 1 and b.txt = 'txt_12345'
order by s.id;

-- unlike Case 4, sq_big has a selective txt term, so it drives as in Case 10
evaluate 'Case 11: the join of Case 10 plus a correlated subquery on sq_big: same plan as Case 10';
--@queryplan
select s.id, b.id from sq_small s, sq_big b
where s.id = b.cat and b.flag = 1 and b.txt = 'txt_12345'
  and (select count(*) from sq_child c where c.big_id = b.id) > 0
order by s.id;

autocommit off;

evaluate 'Case 12: DELETE with the predicate of Case 2: still sscan sq_big, one row deleted and rolled back';
--@queryplan
delete from sq_big b
where b.flag = 1 and b.txt = 'txt_12345'
  and (select count(*) from sq_child c where c.big_id = b.id) > 0;
select count(*) from sq_big where id = 12345;
rollback;
select id, txt from sq_big where id = 12345;

autocommit on;

-- the OR of two conjuncts that share b.flag = 1 is the shape W29 of the attachment of the issue, and the
-- optimizer moves b.flag = 1 out of the OR (see Query stmt), and txt like 'txt_1234%' keeps 11 rows of sq_big
evaluate 'Case 13: control join with an OR of flag = 1 conjuncts, no subquery: sq_big drives, sq_child inner';
--@queryplan
select b.id, j.v from sq_big b, sq_child j
where j.big_id = b.id
  and ((b.flag = 1 and j.v = 2) or (b.flag = 1 and j.v = 3))
  and b.txt like 'txt_1234%'
order by b.id;

-- no row of sq_small hits these ids, so the subquery keeps the rows of Case 13
evaluate 'Case 14: the join of Case 13 plus a correlated subquery on sq_big: same plan and rows as Case 13';
--@queryplan
select b.id, j.v from sq_big b, sq_child j
where j.big_id = b.id
  and ((b.flag = 1 and j.v = 2) or (b.flag = 1 and j.v = 3))
  and b.txt like 'txt_1234%'
  and (select count(*) from sq_small s where s.a_id = b.id) = 0
order by b.id;

-- the txt terms sit inside the OR, so the only selective restriction on sq_big is the one derived from the OR
-- (b.txt = 'txt_12343' or b.txt = 'txt_12344', see Query stmt)
evaluate 'Case 15: control join with txt inside the OR, no subquery: sq_big drives, sq_child inner';
--@queryplan
select b.id, j.v from sq_big b, sq_child j
where j.big_id = b.id
  and ((b.txt = 'txt_12343' and j.v = 2) or (b.txt = 'txt_12344' and j.v = 3))
  and b.flag = 1
order by b.id;

-- the fix multiplies the subquery cost by the selectivity of the restriction derived from the OR, and a_id of
-- sq_small is a multiple of 100, so the subquery keeps the rows of Case 15
evaluate 'Case 16: the join of Case 15 plus a correlated subquery on sq_big: same plan and rows as Case 15';
--@queryplan
select b.id, j.v from sq_big b, sq_child j
where j.big_id = b.id
  and ((b.txt = 'txt_12343' and j.v = 2) or (b.txt = 'txt_12344' and j.v = 3))
  and b.flag = 1
  and (select count(*) from sq_small s where s.a_id = b.id) = 0
order by b.id;

drop table sq_small, sq_child, sq_big, sq_d;
