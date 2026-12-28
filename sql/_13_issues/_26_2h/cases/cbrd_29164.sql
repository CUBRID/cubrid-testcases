/**
 *  This test case verifies CBRD-29164: multi-range key-limit optimization ignores NULLS FIRST/LAST of ORDER BY
 *  columns and returns NULL-keyed rows in the wrong place
 *
 *  An ascending index run returns NULL keys first and a descending run returns them last. The optimizer applied
 *  multi-range key-limit optimization (MRO) to ORDER BY ... LIMIT comparing only ASC/DESC with the index, so for
 *  ASC NULLS LAST and DESC NULLS FIRST each key range of the IN list gave its top rows in index order and the
 *  NULL-keyed rows came first (or the non-NULL rows came first). The fix does not apply MRO to such an ORDER BY,
 *  so the rows are sorted. ORDER BY columns whose NULL ordering is the one the index gives keep MRO.
 *
 *  Coverage:
 *    Case 1:  ASC NULLS LAST on the first sort column returns the non-NULL rows first
 *    Case 2:  DESC NULLS FIRST on the first sort column returns the NULL rows first
 *    Case 3:  the same as Case 1 with the ORDER BY written as select list positions
 *    Case 4:  NULLS LAST on the second sort column orders the NULLs of that column last
 *    Case 5:  DESC NULLS FIRST on a descending index column returns the NULL rows first
 *    Case 6:  ASC NULLS LAST on a descending index column, read backward, returns the non-NULL rows first
 *    Case 7:  the NULL ordering of the index (ASC NULLS FIRST, DESC NULLS LAST) keeps MRO and gives the same rows
 */
drop table if exists t29164, t29164_2, t29164_d;

create table t29164 (id int not null primary key, a int, b int);
create index i_t29164_abid on t29164 (a, b, id);
insert into t29164 values (1, 1, null), (2, 1, 10), (3, 3, null), (4, 3, 20), (5, 5, null), (6, 5, 30), (7, 7, null);

create table t29164_2 (id int not null primary key, a int, b int, c int);
create index i_t29164_2_abcid on t29164_2 (a, b, c, id);
insert into t29164_2 values (1, 1, null, null), (2, 1, 10, 1), (3, 3, null, 2), (4, 3, 20, null), (5, 5, null, 3);
insert into t29164_2 values (6, 5, 30, 4), (7, 1, 10, null), (8, 3, 20, 5), (9, 7, null, null), (10, 5, 30, null);

create table t29164_d (id int not null primary key, a int, b int);
create index i_t29164_d_abid on t29164_d (a, b desc, id);
insert into t29164_d select id, a, b from t29164_2;

update statistics on t29164, t29164_2, t29164_d;

evaluate 'Case 1: ASC NULLS LAST returns the non-NULL rows first; result = 2, 4';
select id, a, b from t29164 where a in (1, 3, 5) order by b nulls last, id limit 2;

evaluate 'Case 2: DESC NULLS FIRST returns the NULL rows first; result = 5, 3';
select id, a, b from t29164 where a in (1, 3, 5) order by b desc nulls first, id desc limit 2;

evaluate 'Case 3: ORDER BY positions with NULLS LAST; result = 2, 4';
select id, a, b from t29164 where a in (1, 3, 5) order by 3 nulls last, 1 limit 2;

evaluate 'Case 4: NULLS LAST on the second sort column; result = 3, 5, 1, 2';
select id, a, b, c from t29164_2 where a in (1, 3, 5) order by b, c nulls last, id limit 4;

evaluate 'Case 5: DESC NULLS FIRST on a descending index column; result = 1, 3';
select id, a, b from t29164_d where a in (1, 3, 5) order by b desc nulls first, id limit 2;

-- b ascending with id descending is the backward order of (a, b desc, id), so MRO reads the index backward
evaluate 'Case 6: ASC NULLS LAST on a descending index column read backward; result = 7, 2';
select id, a, b from t29164_d where a in (1, 3, 5) order by b nulls last, id desc limit 2;

evaluate 'Case 7: ASC NULLS FIRST and DESC NULLS LAST keep multi_range_opt; result = 1, 3 and 6, 4';
--@queryplan
select id, a, b from t29164 where a in (1, 3, 5) order by b nulls first, id limit 2;
--@queryplan
select id, a, b from t29164 where a in (1, 3, 5) order by b desc nulls last, id desc limit 2;

drop table t29164, t29164_2, t29164_d;
