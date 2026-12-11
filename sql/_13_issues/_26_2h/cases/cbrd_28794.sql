/**
 *  This test case verifies CBRD-28794: An ANTI JOIN whose ON condition has a term on the outer table alone
 *  returns fewer rows than LIMIT when the outer table is sorted and limited first
 *
 *  With ORDER BY and LIMIT, the optimizer can sort a table and keep only the first rows before its joins
 *  (temp(sort limit) in the plan). It does so only when the joins after it keep every kept row, and it took
 *  a table joined through its primary key to a NOT NULL foreign key for such a join. It took the inner table
 *  of an ANTI JOIN for one as well, but an ANTI JOIN drops the outer rows that find a match. With an ON term
 *  on the outer table alone, some outer rows find no match and the rest are dropped, so the ANTI JOIN dropped
 *  some of the kept rows. Now the inner table of an ANTI JOIN stays in the part of the plan that is sorted
 *  and limited, so the sort and the limit come after the ANTI JOIN. The cases check the rows and the plan.
 *  Each query is followed by the same query with the NO_SORT_LIMIT hint, whose plan has no sort limit, and
 *  the rows of the two must match.
 *
 *  Coverage:
 *    Case 1:  ANTI JOIN with an ON term on the outer table alone - no sort limit before the ANTI JOIN
 *    Case 2:  the same ANTI JOIN followed by a LEFT OUTER JOIN - the sort limit is above the ANTI JOIN
 *    Case 3:  control, the same join as an INNER JOIN - the sort limit stays on the outer table
 */

drop table if exists t_child;
drop table if exists t_parent, t_extra;
create table t_parent (id int primary key);
create table t_child (id int, pid int not null, flag int, constraint fk_child_pid foreign key (pid) references t_parent (id));
create table t_extra (id int primary key);
insert into t_parent values (1);
-- 1000 rows, as in the issue: with this many rows a plan that sorts t_child and keeps 3 rows before the join is cheaper
insert into t_child select level, 1, mod (level, 2) from db_root connect by level <= 1000;
insert into t_extra values (2), (4);
update statistics on t_parent, t_child, t_extra;


evaluate 'Case 1: ANTI JOIN with an ON term on the outer table alone is not sorted and limited before the join; result = 2, 4, 6';
--@queryplan
select t_child.id from t_child anti join t_parent on t_parent.id = t_child.pid and t_child.flag = 1 order by t_child.id limit 3;
--@queryplan
select /*+ no_sort_limit */ t_child.id from t_child anti join t_parent on t_parent.id = t_child.pid and t_child.flag = 1 order by t_child.id limit 3;


evaluate 'Case 2: the same ANTI JOIN followed by a LEFT OUTER JOIN is sorted and limited after the ANTI JOIN; result = (2, 2), (4, 4), (6, null)';
--@queryplan
select t_child.id as child_id, t_extra.id as extra_id from t_child anti join t_parent on t_parent.id = t_child.pid and t_child.flag = 1 left outer join t_extra on t_extra.id = t_child.id order by t_child.id limit 3;
--@queryplan
select /*+ no_sort_limit */ t_child.id as child_id, t_extra.id as extra_id from t_child anti join t_parent on t_parent.id = t_child.pid and t_child.flag = 1 left outer join t_extra on t_extra.id = t_child.id order by t_child.id limit 3;


evaluate 'Case 3: control, the same join as an INNER JOIN is still sorted and limited before the join; result = (1, 1), (3, 1), (5, 1)';
--@queryplan
select t_child.id as child_id, t_parent.id as parent_id from t_child inner join t_parent on t_parent.id = t_child.pid and t_child.flag = 1 order by t_child.id limit 3;
--@queryplan
select /*+ no_sort_limit */ t_child.id as child_id, t_parent.id as parent_id from t_child inner join t_parent on t_parent.id = t_child.pid and t_child.flag = 1 order by t_child.id limit 3;


drop table t_child;
drop table t_parent, t_extra;
