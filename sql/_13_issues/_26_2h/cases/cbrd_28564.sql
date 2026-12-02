/**
 *  This test case verifies CBRD-28564: a GROUP BY with the INDEX_LS hint and a correlated NOT EXISTS lost the group
 *  of NULL
 *
 *  A B-tree holds no key whose columns are all NULL, so a loose index scan never reads such a row. The scan was used
 *  whenever a term of the query touched the index, as if any term rejected that row, but a NOT EXISTS whose subquery
 *  reads the key is TRUE for a NULL key, and the group of NULL and the NULL row of DISTINCT were lost. The loose index
 *  scan is now used only when a term or a NOT NULL key column rules such a row out. Each query with the hint is
 *  followed by its twin without the hint, and the plans show where the loose index scan stays.
 *
 *  Coverage:
 *    Case 1: the query of the issue, a GROUP BY with a correlated NOT EXISTS, keeps the group of NULL
 *    Case 2: DISTINCT with the same NOT EXISTS keeps the NULL row
 *    Case 3: a NOT EXISTS whose subquery compares the key by equality keeps the group of NULL
 *    Case 4: a term that rejects a NULL key keeps the loose index scan, alone and with the NOT EXISTS
 *    Case 5: a NOT NULL key column keeps the loose index scan with the NOT EXISTS
 */
drop table if exists t_sub, t_ils, t_ils_nn;
create table t_sub (c0 varchar(10));
insert into t_sub values ('a'), ('b');
create table t_ils (c0 smallint, c2 varchar(24));
create index i_ils_key on t_ils (c2 desc, c0 desc);
-- the first row has no key in i_ils_key, since its key is all NULL
insert into t_ils values (null, null), (null, ''), (null, 'x'), (null, 'y'), (5, 'x');
-- with these statistics the queries with the hint take the loose index scan before the fix
update statistics on t_ils with fullscan;
create table t_ils_nn (c0 smallint not null, c2 varchar(24));
create index i_nn_key on t_ils_nn (c2 desc, c0 desc);
insert into t_ils_nn values (1, null), (2, ''), (3, 'x'), (4, 'y'), (5, 'x');
update statistics on t_ils_nn with fullscan;

evaluate 'Case 1: the query of the issue keeps the group of NULL; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls use_hash */ c2, max(lower(cast(7.6609213e7 as varchar) || c2)) from t_ils where not exists (select 1 from t_sub where t_ils.c2 not between t_ils.c2 and t_ils.c2) group by c2 order by 1;
select c2, max(lower(cast(7.6609213e7 as varchar) || c2)) from t_ils where not exists (select 1 from t_sub where t_ils.c2 not between t_ils.c2 and t_ils.c2) group by c2 order by 1;

evaluate 'Case 2: DISTINCT with the same NOT EXISTS keeps the NULL row; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ distinct c2 from t_ils where not exists (select 1 from t_sub where t_ils.c2 not between t_ils.c2 and t_ils.c2) order by 1;
select distinct c2 from t_ils where not exists (select 1 from t_sub where t_ils.c2 not between t_ils.c2 and t_ils.c2) order by 1;

evaluate 'Case 3: a NOT EXISTS with an equality on the key keeps the group of NULL; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ c2, max(c2) from t_ils where not exists (select 1 from t_sub where t_sub.c0 = t_ils.c2) group by c2 order by 1;
select c2, max(c2) from t_ils where not exists (select 1 from t_sub where t_sub.c0 = t_ils.c2) group by c2 order by 1;

evaluate 'Case 4: a term that rejects a NULL key keeps the loose index scan; result = empty, x, y four times';
--@queryplan
select /*+ index_ls */ c2, max(c2) from t_ils where t_ils.c2 >= '' group by c2 order by 1;
select c2, max(c2) from t_ils where t_ils.c2 >= '' group by c2 order by 1;
--@queryplan
select /*+ index_ls */ c2, max(c2) from t_ils where not exists (select 1 from t_sub where t_ils.c2 not between t_ils.c2 and t_ils.c2) and t_ils.c2 >= '' group by c2 order by 1;
select c2, max(c2) from t_ils where not exists (select 1 from t_sub where t_ils.c2 not between t_ils.c2 and t_ils.c2) and t_ils.c2 >= '' group by c2 order by 1;

evaluate 'Case 5: a NOT NULL key column keeps the loose index scan; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ c2, max(c2) from t_ils_nn where not exists (select 1 from t_sub where t_ils_nn.c2 not between t_ils_nn.c2 and t_ils_nn.c2) group by c2 order by 1;
select c2, max(c2) from t_ils_nn where not exists (select 1 from t_sub where t_ils_nn.c2 not between t_ils_nn.c2 and t_ils_nn.c2) group by c2 order by 1;

drop table t_sub, t_ils, t_ils_nn;
