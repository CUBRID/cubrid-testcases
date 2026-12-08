/**
 *  This test case verifies CBRD-28564: a GROUP BY with the INDEX_LS hint and a correlated NOT EXISTS lost the group
 *  of NULL
 *
 *  A B-tree holds no key whose columns are all NULL, so a loose index scan never reads such a row. The scan was used
 *  whenever a term of the query touched the index, as if any term rejected that row, but a NOT EXISTS whose subquery
 *  reads the key is TRUE for a NULL key, and the group of NULL and the NULL row of DISTINCT were lost. A query with
 *  aggregates and no GROUP BY skipped the check, although NVL of the key reads a value from that row. The loose index
 *  scan is now used only when a term or a NOT NULL key column rules such a row out, or when every aggregate of such a
 *  query reads a plain key column, which is NULL in that row. The ON condition of an inner join or of an IN subquery
 *  counts as such a term, since that join drops the rows it does not match, and so does the ON condition of a LEFT
 *  OUTER JOIN on the side it pads with NULL, whose rows show only where the condition holds, while the ON condition
 *  of an outer join does not filter its preserved rows. An aggregate in a subquery belongs to the subquery and is not
 *  checked. Each query with the hint is
 *  followed by its twin without the hint, and the plans show where the loose index scan stays.
 *
 *  Coverage:
 *    Case 1: the query of the issue, a GROUP BY with a correlated NOT EXISTS, keeps the group of NULL
 *    Case 2: DISTINCT with the same NOT EXISTS keeps the NULL row
 *    Case 3: a NOT EXISTS whose subquery compares the key by equality keeps the group of NULL
 *    Case 4: a term that rejects a NULL key keeps the loose index scan, alone and with the NOT EXISTS
 *    Case 5: a NOT NULL key column keeps the loose index scan with the NOT EXISTS
 *    Case 6: an aggregate with no GROUP BY that reads NVL of the key counts the row whose key is all NULL, and one of the plain key column keeps the loose index scan
 *    Case 7: the ON condition of an outer join keeps the NULL row of the preserved table
 *    Case 8: a key term on the indexed expression of a function index keeps the loose index scan
 *    Case 9: NVL of the key next to an aggregate of the plain key column turns the loose index scan off, in either order
 *    Case 10: an aggregate in a subquery belongs to the subquery and keeps the loose index scan
 *    Case 11: the ON condition of an IN subquery, and of an inner join next to an outer join, rejects a NULL key and keeps the loose index scan
 *    Case 12: the ON condition of a LEFT OUTER JOIN on the side it pads with NULL rejects a NULL key and keeps the loose index scan, and the preserved side of a RIGHT OUTER JOIN keeps the NULL row
 *    Case 13: an EXISTS whose ON condition does not reject a NULL key, and an EXISTS over an aggregate, keep the NULL row
 *    Case 14: a term on a plain key column of a function index keeps the loose index scan
 */
drop table if exists t_sub, t_ils, t_ils_nn, t_ils_fn, t_in;
create table t_sub (s_val varchar(10));
insert into t_sub values ('a'), ('b');
create table t_ils (k_num smallint, k_str varchar(24));
create index i_ils_key on t_ils (k_str desc, k_num desc);
-- the first row has no key in i_ils_key, since its key is all NULL
insert into t_ils values (null, null), (null, ''), (null, 'x'), (null, 'y'), (5, 'x');
-- with these statistics the queries with the hint take the loose index scan before the fix
update statistics on t_ils with fullscan;
create table t_ils_nn (k_num smallint not null, k_str varchar(24));
create index i_nn_key on t_ils_nn (k_str desc, k_num desc);
insert into t_ils_nn values (1, null), (2, ''), (3, 'x'), (4, 'y'), (5, 'x');
update statistics on t_ils_nn with fullscan;
create table t_ils_fn (id int primary key, a varchar(10), b int, c int, d int, e int, f int, g int, h int);
create index i_fn_key on t_ils_fn (lower(a), b, c, d, e, f, g, h);
insert into t_ils_fn values (1, 'Aa', 1, 1, 1, 1, 1, 1, 1), (2, 'bB', 2, 2, 2, 2, 2, 2, 2), (3, 'cc', 3, 3, 3, 3, 3, 3, 3);
insert into t_ils_fn values (4, 'Dd', 4, 4, 4, 4, 4, 4, 4), (5, null, null, null, null, null, null, null, null);
update statistics on t_ils_fn with fullscan;
create table t_in (s_val varchar(24));
insert into t_in values (''), ('x'), ('x');
update statistics on t_in with fullscan;

evaluate 'Case 1: the query of the issue keeps the group of NULL; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls use_hash */ k_str, max(lower(cast(7.6609213e7 as varchar) || k_str)) from t_ils where not exists (select 1 from t_sub where t_ils.k_str not between t_ils.k_str and t_ils.k_str) group by k_str order by 1;
select k_str, max(lower(cast(7.6609213e7 as varchar) || k_str)) from t_ils where not exists (select 1 from t_sub where t_ils.k_str not between t_ils.k_str and t_ils.k_str) group by k_str order by 1;

evaluate 'Case 2: DISTINCT with the same NOT EXISTS keeps the NULL row; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ distinct k_str from t_ils where not exists (select 1 from t_sub where t_ils.k_str not between t_ils.k_str and t_ils.k_str) order by 1;
select distinct k_str from t_ils where not exists (select 1 from t_sub where t_ils.k_str not between t_ils.k_str and t_ils.k_str) order by 1;

evaluate 'Case 3: a NOT EXISTS with an equality on the key keeps the group of NULL; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ k_str, max(k_str) from t_ils where not exists (select 1 from t_sub where t_sub.s_val = t_ils.k_str) group by k_str order by 1;
select k_str, max(k_str) from t_ils where not exists (select 1 from t_sub where t_sub.s_val = t_ils.k_str) group by k_str order by 1;

evaluate 'Case 4: a term that rejects a NULL key keeps the loose index scan; result = empty, x, y four times';
--@queryplan
select /*+ index_ls */ k_str, max(k_str) from t_ils where t_ils.k_str >= '' group by k_str order by 1;
select k_str, max(k_str) from t_ils where t_ils.k_str >= '' group by k_str order by 1;
--@queryplan
select /*+ index_ls */ k_str, max(k_str) from t_ils where not exists (select 1 from t_sub where t_ils.k_str not between t_ils.k_str and t_ils.k_str) and t_ils.k_str >= '' group by k_str order by 1;
select k_str, max(k_str) from t_ils where not exists (select 1 from t_sub where t_ils.k_str not between t_ils.k_str and t_ils.k_str) and t_ils.k_str >= '' group by k_str order by 1;

evaluate 'Case 5: a NOT NULL key column keeps the loose index scan; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ k_str, max(k_str) from t_ils_nn where not exists (select 1 from t_sub where t_ils_nn.k_str not between t_ils_nn.k_str and t_ils_nn.k_str) group by k_str order by 1;
select k_str, max(k_str) from t_ils_nn where not exists (select 1 from t_sub where t_ils_nn.k_str not between t_ils_nn.k_str and t_ils_nn.k_str) group by k_str order by 1;

evaluate 'Case 6: aggregates with no GROUP BY; result = z twice, 4 twice, 3 twice';
--@queryplan
select /*+ index_ls */ max(nvl(k_str, 'z')) from t_ils;
select max(nvl(k_str, 'z')) from t_ils;
--@queryplan
select /*+ index_ls */ count(distinct nvl(k_str, '-')) from t_ils;
select count(distinct nvl(k_str, '-')) from t_ils;
-- an aggregate of the plain key column skips the NULL of the row whose key is all NULL
--@queryplan
select /*+ index_ls */ count(distinct k_str) from t_ils;
select count(distinct k_str) from t_ils;

evaluate 'Case 7: the ON condition of an outer join keeps the NULL row of the preserved table; result = NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ distinct t_ils.k_str from t_ils left outer join t_sub on t_sub.s_val = t_ils.k_str order by 1;
select distinct t_ils.k_str from t_ils left outer join t_sub on t_sub.s_val = t_ils.k_str order by 1;

evaluate 'Case 8: a key term on the indexed expression of a function index keeps the loose index scan; result = cc, dd twice';
--@queryplan
select /*+ recompile index_ls */ distinct lower(a) from t_ils_fn where lower(a) > 'c' order by 1;
select distinct lower(a) from t_ils_fn where lower(a) > 'c' order by 1;

evaluate 'Case 9: NVL of the key next to an aggregate of the plain key column, in either order; result = 3 and z four times';
--@queryplan
select /*+ index_ls */ count(distinct k_str), max(nvl(k_str, 'z')) from t_ils;
select count(distinct k_str), max(nvl(k_str, 'z')) from t_ils;
--@queryplan
select /*+ index_ls */ max(nvl(k_str, 'z')), count(distinct k_str) from t_ils;
select max(nvl(k_str, 'z')), count(distinct k_str) from t_ils;

evaluate 'Case 10: an aggregate in a subquery belongs to the subquery and keeps the loose index scan; result = 3 and b twice, 3 and y twice';
--@queryplan
select /*+ index_ls */ count(distinct k_str), (select max(s_val) from t_sub) from t_ils;
select count(distinct k_str), (select max(s_val) from t_sub) from t_ils;
--@queryplan
select /*+ index_ls */ count(distinct k_str), max(k_str) from t_ils having max(k_str) > (select min(s_val) from t_sub);
select count(distinct k_str), max(k_str) from t_ils having max(k_str) > (select min(s_val) from t_sub);

evaluate 'Case 11: the ON condition of an IN subquery and of an inner join next to an outer join keeps the loose index scan; result = empty, x four times';
--@queryplan
select /*+ index_ls */ distinct k_str from t_ils where k_str in (select s_val from t_in) order by 1;
select distinct k_str from t_ils where k_str in (select s_val from t_in) order by 1;
--@queryplan
select /*+ index_ls */ distinct t_ils.k_str from t_ils left outer join t_sub on t_sub.s_val = t_ils.k_str inner join t_in on t_in.s_val = t_ils.k_str order by 1;
select distinct t_ils.k_str from t_ils left outer join t_sub on t_sub.s_val = t_ils.k_str inner join t_in on t_in.s_val = t_ils.k_str order by 1;

evaluate 'Case 12: the ON condition of a LEFT OUTER JOIN on the side it pads with NULL keeps the loose index scan, and the preserved side of a RIGHT OUTER JOIN keeps the NULL row; result = empty, x twice, then NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ distinct t_ils.k_str from t_in left outer join t_ils on t_in.s_val = t_ils.k_str order by 1;
select distinct t_ils.k_str from t_in left outer join t_ils on t_in.s_val = t_ils.k_str order by 1;
--@queryplan
select /*+ index_ls */ distinct t_ils.k_str from t_sub right outer join t_ils on t_sub.s_val = t_ils.k_str order by 1;
select distinct t_ils.k_str from t_sub right outer join t_ils on t_sub.s_val = t_ils.k_str order by 1;

evaluate 'Case 13: an EXISTS whose ON condition does not reject a NULL key, and an EXISTS over an aggregate, keep the NULL row; result = NULL twice, then NULL, empty, x, y twice';
--@queryplan
select /*+ index_ls */ distinct k_str from t_ils where exists (select 1 from t_sub where t_sub.s_val = nvl(t_ils.k_str, 'a')) order by 1;
select distinct k_str from t_ils where exists (select 1 from t_sub where t_sub.s_val = nvl(t_ils.k_str, 'a')) order by 1;
--@queryplan
select /*+ index_ls */ distinct k_str from t_ils where exists (select max(s_val) from t_sub where t_sub.s_val = t_ils.k_str) order by 1;
select distinct k_str from t_ils where exists (select max(s_val) from t_sub where t_sub.s_val = t_ils.k_str) order by 1;

evaluate 'Case 14: a term on a plain key column of a function index keeps the loose index scan; result = aa 1, bb 2, cc 3, dd 4 twice';
--@queryplan
select /*+ recompile index_ls */ distinct lower(a), b from t_ils_fn where b > 0 order by 1, 2;
select distinct lower(a), b from t_ils_fn where b > 0 order by 1, 2;

drop table t_sub, t_ils, t_ils_nn, t_ils_fn, t_in;
