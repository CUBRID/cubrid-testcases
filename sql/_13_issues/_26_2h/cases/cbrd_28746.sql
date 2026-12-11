/**
 *  This test case verifies CBRD-28746: a LEFT JOIN reduced under DISK_SIZE and MIN with ROWNUM under the MIN and MAX optimization
 *
 *  DISK_SIZE of NULL is 0, but the rewriter took the function as NULL on a NULL operand and reduced a LEFT JOIN
 *  whose WHERE compares DISK_SIZE of an inner column with 0, so the NULL-extended row was lost.  The MIN and MAX
 *  index optimization added a NOT NULL filter on the column among the scan predicates, which changed the rows
 *  that ROWNUM counts.
 *
 *  Coverage:
 *    Case 1:  LEFT JOIN with DISK_SIZE of an inner column equal to 0 - the NULL-extended row comes back
 *    Case 2:  the same rows written with IS NULL
 *    Case 3:  MIN with ROWNUM counts the first three rows by id - result 30
 *    Case 4:  the first three rows by id that Case 3 aggregates
 *    Case 5:  MIN without ROWNUM - result 10
 */
drop table if exists t_outer, t_inner, t_minrow;

create table t_outer (id int);
create table t_inner (id int, c varchar(10));
insert into t_outer values (1), (2);
-- t_outer id 2 has no partner: its row is NULL-extended
insert into t_inner values (1, 'x');

evaluate 'Case 1: LEFT JOIN with DISK_SIZE of an inner column equal to 0; result = (2, NULL)';
--@queryplan
select o.id, i.c from t_outer o left join t_inner i on o.id = i.id where disk_size (i.c) = 0 order by 1;

evaluate 'Case 2: the same rows written with IS NULL';
select o.id, i.c from t_outer o left join t_inner i on o.id = i.id where i.c is null order by 1;

create table t_minrow (id int primary key, a int, b int);
insert into t_minrow values (1, 5, null), (2, 5, null), (3, 5, 30), (4, 5, 10), (5, 5, 20);

-- id > 0 with the primary key makes the scan read the rows by id, so ROWNUM counts ids 1, 2, 3
evaluate 'Case 3: MIN with ROWNUM counts the first three rows by id; result = 30';
select min (b) from t_minrow where a = 5 and id > 0 and rownum <= 3 using index pk_t_minrow_id;

evaluate 'Case 4: the first three rows by id that Case 3 aggregates';
select id, b from t_minrow where a = 5 and id > 0 and rownum <= 3 using index pk_t_minrow_id order by id;

evaluate 'Case 5: MIN without ROWNUM; result = 10';
select min (b) from t_minrow where a = 5;

drop table t_outer, t_inner, t_minrow;
