/**
 *  This test case verifies CBRD-26259: ORDER BY skip with a composite index whose other key column
 *  is NOT NULL, and the nullable operators that must not prove a column NOT NULL
 *
 *  A. qo_validate_index_for_sort () - a B-tree index leaves out a row only when every key column
 *     is NULL, so the fix lets an ORDER BY or GROUP BY skip a sort when ANY key column of a plain
 *     composite index is proven NOT NULL: by the schema (even for a key column that the query
 *     does not reference), by an IS NOT NULL term, or by a term that rejects NULL. Before the fix
 *     only the sorted column itself was checked. The fix also resolves CBRD-27467, the
 *     descending scans.
 *  B. qo_check_nullable_op () - an operator that can be TRUE for a NULL operand must prove
 *     nothing. The fix classifies = ALL and NOT IN with a subquery or an empty set, NOT IN with
 *     a host variable, NOT EXISTS, IS NOT, IS UNKNOWN and the NULL-safe equality as nullable, and
 *     both the sort skip and the reduction of a LEFT OUTER JOIN to an INNER JOIN use that
 *     classification.
 *     Before the fix such a term proved the column NOT NULL, so an ORDER BY or GROUP BY skip
 *     lost the row whose index key is all NULL, and a LEFT OUTER JOIN lost its padding rows.
 *
 *  Each ORDER BY or GROUP BY case runs its query and then the same query with USING INDEX NONE,
 *  so the two blocks of the answer file must match, and where the case has a trace, the trace of
 *  the first query shows whether the sort was skipped (skip order by or group by nosort). A case of part B also fails
 *  by its rows: a wrong skip drops the row (NULL, NULL), and a wrong reduction drops the rows of
 *  oa that have no match in ob. CTP masks the digits of a trace, so the TC checks only its
 *  lines, and the tables, columns and indexes differ in letters.
 *
 *  Coverage:
 *    Case 1:  w - the third key c is schema NOT NULL and not in the query, ORDER BY a skips the sort
 *    Case 2:  t - WHERE b > 0 proves the second key NOT NULL, ORDER BY a skips the sort
 *    Case 3:  w - GROUP BY a skips the sort, the NULL group stays
 *    Case 4:  t - WHERE a = 3 OR b = 1 proves nothing, ORDER BY a keeps the sort
 *    Case 5:  w - GROUP BY a WITH ROLLUP skips the sort (CBRD-27468), the NULL group and the total stay
 *    Case 6:  ws - a single-column index on a nullable column, GROUP BY a keeps the NULL group
 *    Case 7:  w - GROUP BY a DESC skips the sort through a descending scan (CBRD-27467)
 *    Case 8:  w - ORDER BY a DESC, b DESC skips the sort through a descending scan (CBRD-27467)
 *    Case 9:  wn - the query of Case 1 on data with no NULL skips the sort
 *    Case 10: u - a = ALL (empty subquery) keeps the sort and the row (NULL, NULL)
 *    Case 11: u - a NOT IN (empty subquery) keeps the row (NULL, NULL)
 *    Case 12: u - NOT EXISTS (correlated subquery, NO_UNNEST) keeps the sort and the row (NULL, NULL)
 *    Case 13: oa LEFT OUTER JOIN ob - ob.j = ALL (empty subquery) keeps the padding rows
 *    Case 14: oa LEFT OUTER JOIN ob - ob.j NOT IN (empty subquery) keeps the padding rows
 *    Case 15: oa LEFT OUTER JOIN ob - NOT EXISTS (correlated on ob.j, NO_UNNEST) keeps the padding rows
 *    Case 16: u - a NOT IN a host variable bound to an empty set keeps the row (NULL, NULL)
 *    Case 17: u - a = ALL of an empty set literal keeps the row (NULL, NULL)
 *    Case 18: u - a NOT IN an empty set literal keeps the row (NULL, NULL)
 *    Case 19: u - (a > 0) IS NOT TRUE keeps the sort and the row (NULL, NULL)
 *    Case 20: oa LEFT OUTER JOIN ob - ob.j <=> NULL keeps the padding rows
 *    Case 21: u - (a > 0) IS UNKNOWN keeps the sort and the row (NULL, NULL)
 *    Case 22: u - (a > 0) IS UNKNOWN with GROUP BY a keeps the sort and both NULL rows
 *    Case 23: oa LEFT OUTER JOIN ob - (ob.j > 0) IS UNKNOWN keeps the padding rows
 *    Case 24: the query of Case 23 through an inline view on the inner side
 *    Case 25: issue repro 1 - ra, the second key b is schema NOT NULL, the ROWNUM page over
 *             ORDER BY a skips the sort
 *    Case 26: issue repro 2 - rb, WHERE b > 0 proves the second key NOT NULL, the ROWNUM page over
 *             ORDER BY a skips the sort
 *    Case 27: issue repro 3 - rc, the first key a is schema NOT NULL, the ROWNUM page skips the sort
 *             before the fix as well
 *    Case 28: t - WHERE b IS NOT NULL proves the second key NOT NULL, ORDER BY a skips the sort
 *    Case 29: u - (a > 0) IS TRUE and (a > 2) IS FALSE reject NULL, ORDER BY a skips the sort
 *    Case 30: u - a NOT IN a set that is not empty rejects NULL, ORDER BY a skips the sort
 *    Case 31: oa LEFT OUTER JOIN ob - (ob.j > 0) IS NOT TRUE keeps the padding rows
 *    Case 32: oa LEFT OUTER JOIN ob - ob.j NOT IN an empty set literal keeps the padding rows
 *    Case 33: oa LEFT OUTER JOIN ob - ob.j = ALL of an empty set literal keeps the padding rows
 *    Case 34: t - WHERE b IS NOT NULL with an OR on b proves the second key only by the IS NOT NULL
 *             term, ORDER BY a skips the sort
 */

set system parameters 'dont_reuse_heap_file=yes';

drop table if exists w, wn, ws, t, u, v, oa, ob, ra, rb, rc;

-- w and wn have the same shape: a and b nullable, the third key c schema NOT NULL, and wn has no NULL
create table w (a int, b int, c int not null);
create index i_w_abc on w (a, b, c);
insert into w values
  (1,10,100),(1,11,101),
  (NULL,NULL,200),(NULL,21,201),(NULL,22,202),
  (2,NULL,300);

create table wn (a int, b int, c int not null);
create index i_wn_abc on wn (a, b, c);
insert into wn values (1,10,100),(1,11,101),(2,20,200),(2,21,201),(3,30,300);

-- ws has a single-column index on a nullable column, so no other key can prove anything
create table ws (a int);
create index i_ws_a on ws (a);
insert into ws values (1),(1),(NULL),(NULL),(NULL),(2);

-- t has no schema NOT NULL, so only a term of the query can prove a key NOT NULL
create table t (a int, b int);
create index i_t_ab on t (a, b);
insert into t values (3,1),(3,NULL),(3,7),(NULL,5),(NULL,NULL),(2,NULL);

-- the composite index of u leaves out the row (NULL, NULL), so a wrong skip drops it
create table u (a int, b int);
create index i_u_ab on u (a, b);
insert into u values (3,1),(NULL,5),(NULL,NULL),(2,NULL);

create table v (x int);
insert into v values (1),(5);

-- oa has the rows 2 and 3 that match no row of ob
create table oa (i int);
insert into oa values (1),(2),(3);
create table ob (i int, j int);
insert into ob values (1, 10);

-- ra, rb and rc are the three tables of the issue repro, with rows where the first key a is NULL
create table ra (a int, b int not null);
create index i_ra_ab on ra (a, b);
insert into ra values (3,1),(NULL,2),(1,3),(NULL,4),(2,5);

create table rb (a int, b int);
create index i_rb_ab on rb (a, b);
insert into rb values (3,1),(NULL,2),(1,3),(NULL,NULL),(2,-5),(4,NULL);

create table rc (a int not null, b int);
create index i_rc_ab on rc (a, b);
insert into rc values (3,1),(5,2),(1,3),(4,NULL),(2,-5);

evaluate 'Case 1: w, the third key c is schema NOT NULL and not in the query, ORDER BY a skips the sort; result = rows of the control';
set trace on;
select a, b from w order by a, b;
show trace;
set trace off;
select a, b from w using index none order by a, b;

evaluate 'Case 2: t, WHERE b > 0 proves the second key NOT NULL, ORDER BY a skips the sort; result = rows of the control';
set trace on;
select a, b from t where b > 0 order by a, b;
show trace;
set trace off;
select a, b from t where b > 0 using index none order by a, b;

evaluate 'Case 3: w, GROUP BY a skips the sort, the NULL group stays; result = rows of the control';
set trace on;
select a, count(*) from w group by a;
show trace;
set trace off;
select a, count(*) from w group by a using index none;

-- unlike Case 2, the OR leaves no term that rejects NULL on every row
evaluate 'Case 4: t, WHERE a = 3 OR b = 1 proves nothing, ORDER BY a keeps the sort; result = rows of the control';
set trace on;
select a, b from t where a = 3 or b = 1 order by a, b;
show trace;
set trace off;
select a, b from t where a = 3 or b = 1 using index none order by a, b;

-- CBRD-27468 lets GROUP BY WITH ROLLUP skip the sort, and the proof of Case 3 lets it use i_w_abc
evaluate 'Case 5: w, GROUP BY a WITH ROLLUP skips the sort, the NULL group and the total stay; result = rows of the control';
set trace on;
select a, count(*) from w group by a with rollup;
show trace;
set trace off;
select a, count(*) from w group by a with rollup using index none;

evaluate 'Case 6: ws, a single-column index on a nullable column, GROUP BY a keeps the NULL group; result = rows of the control';
select a, count(*) from ws group by a;
select a, count(*) from ws group by a using index none;

evaluate 'Case 7: w, GROUP BY a DESC skips the sort through a descending scan; result = rows of the control';
set trace on;
select a, count(*) from w group by a desc;
show trace;
set trace off;
select a, count(*) from w group by a desc using index none;

-- qo_check_orderby_skip_descending () is another function than the one of the GROUP BY of Case 7
evaluate 'Case 8: w, ORDER BY a DESC, b DESC skips the sort through a descending scan; result = rows of the control';
set trace on;
select a, b from w order by a desc, b desc;
show trace;
set trace off;
select a, b from w using index none order by a desc, b desc;

evaluate 'Case 9: wn, the query of Case 1 on data with no NULL skips the sort; result = rows of the control';
set trace on;
select a, b from wn order by a, b;
show trace;
set trace off;
select a, b from wn using index none order by a, b;

-- Case 10 to 12, 16 to 19, 21 and 22 put the nullable term on the sorted column a, which the check before
-- the fix already read, so a build that takes the term for a NOT NULL proof skips the sort and drops the row (NULL, NULL).
-- Case 13 to 15, 20, 23, 24 and 31 to 33 put it on ob.j of a LEFT OUTER JOIN, and a build that takes it for a proof
-- reduces the join to an INNER JOIN and drops the padding rows
evaluate 'Case 10: u, a = ALL (empty subquery) keeps the sort and the row (NULL, NULL); result = rows of the control';
set trace on;
select a, b from u where a = all (select a from u where a > 1000) order by a, b;
show trace;
set trace off;
select a, b from u where a = all (select a from u where a > 1000) using index none order by a, b;

evaluate 'Case 11: u, a NOT IN (empty subquery) keeps the row (NULL, NULL); result = rows of the control';
select a, b from u where a not in (select a from u where a > 1000) order by a, b;
select a, b from u where a not in (select a from u where a > 1000) using index none order by a, b;

-- without NO_UNNEST the NOT EXISTS becomes an ANTI JOIN (CBRD-26872) and never reaches qo_check_nullable_op ()
evaluate 'Case 12: u, NOT EXISTS (correlated subquery) keeps the sort and the row (NULL, NULL); result = rows of the control';
set trace on;
select a, b from u where not exists (select /*+ NO_UNNEST */ 1 from v where v.x = u.a) order by a, b;
show trace;
set trace off;
select a, b from u where not exists (select /*+ NO_UNNEST */ 1 from v where v.x = u.a) using index none order by a, b;

evaluate 'Case 13: oa LEFT OUTER JOIN ob, ob.j = ALL (empty subquery) keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where ob.j = all (select x from v where x > 1000) order by oa.i;

evaluate 'Case 14: oa LEFT OUTER JOIN ob, ob.j NOT IN (empty subquery) keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where ob.j not in (select x from v where x > 1000) order by oa.i;

evaluate 'Case 15: oa LEFT OUTER JOIN ob, NOT EXISTS (correlated on ob.j) keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where not exists (select /*+ NO_UNNEST */ 1 from v where v.x = ob.j) order by oa.i;

evaluate 'Case 16: u, a NOT IN a host variable bound to an empty set keeps the row (NULL, NULL); result = rows of the control';
prepare st_hv from 'select a, b from u where a not in ? order by a, b';
execute st_hv using {};
deallocate prepare st_hv;
prepare st_hv_ctl from 'select a, b from u where a not in ? using index none order by a, b';
execute st_hv_ctl using {};
deallocate prepare st_hv_ctl;

evaluate 'Case 17: u, a = ALL of an empty set literal keeps the row (NULL, NULL); result = rows of the control';
select a, b from u where a = all {} order by a, b;
select a, b from u where a = all {} using index none order by a, b;

evaluate 'Case 18: u, a NOT IN an empty set literal keeps the row (NULL, NULL); result = rows of the control';
select a, b from u where a not in {} order by a, b;
select a, b from u where a not in {} using index none order by a, b;

evaluate 'Case 19: u, (a > 0) IS NOT TRUE keeps the sort and the row (NULL, NULL); result = rows of the control';
set trace on;
select a, b from u where (a > 0) is not true order by a, b;
show trace;
set trace off;
select a, b from u where (a > 0) is not true using index none order by a, b;

evaluate 'Case 20: oa LEFT OUTER JOIN ob, ob.j <=> NULL keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where ob.j <=> null order by oa.i;

evaluate 'Case 21: u, (a > 0) IS UNKNOWN keeps the sort and the row (NULL, NULL); result = rows of the control';
set trace on;
select a, b from u where (a > 0) is unknown order by a, b;
show trace;
set trace off;
select a, b from u where (a > 0) is unknown using index none order by a, b;

evaluate 'Case 22: u, (a > 0) IS UNKNOWN with GROUP BY a keeps the sort and both NULL rows; result = rows of the control';
set trace on;
select a, count(*) from u where (a > 0) is unknown group by a;
show trace;
set trace off;
select a, count(*) from u where (a > 0) is unknown group by a using index none;

evaluate 'Case 23: oa LEFT OUTER JOIN ob, (ob.j > 0) IS UNKNOWN keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where (ob.j > 0) is unknown order by oa.i;

evaluate 'Case 24: the query of Case 23 through an inline view on the inner side keeps the padding rows 2 and 3';
select oa.i, d.i, d.j from oa left outer join (select i, j from ob) d on oa.i = d.i
where (d.j > 0) is unknown order by oa.i;

-- Case 25 to 27 are the three queries of the issue repro, a ROWNUM page over an ORDER BY in an inline view,
-- with the data above and the recompile hint of the repro, and each is followed by the same page read with USING INDEX NONE
evaluate 'Case 25: issue repro 1, ra, the second key b is schema NOT NULL, the ROWNUM page over ORDER BY a skips the sort; result = rows of the control';
set trace on;
select /*+ recompile */ * from (select rownum rn, s.* from (select aa.a from ra aa order by aa.a) s) z where rn >= 0 + 1 and rn <= 0 + 10;
show trace;
set trace off;
select /*+ recompile */ * from (select rownum rn, s.* from (select aa.a from ra aa using index none order by aa.a) s) z where rn >= 0 + 1 and rn <= 0 + 10;

evaluate 'Case 26: issue repro 2, rb, WHERE b > 0 proves the second key NOT NULL, the ROWNUM page over ORDER BY a skips the sort; result = rows of the control';
set trace on;
select /*+ recompile */ * from (select rownum rn, s.* from (select aa.a from rb aa where b > 0 order by aa.a) s) z where rn >= 0 + 1 and rn <= 0 + 10;
show trace;
set trace off;
select /*+ recompile */ * from (select rownum rn, s.* from (select aa.a from rb aa where b > 0 using index none order by aa.a) s) z where rn >= 0 + 1 and rn <= 0 + 10;

-- the first key of rc is schema NOT NULL, so Case 27 skips the sort before the fix as well, as the issue says
evaluate 'Case 27: issue repro 3, rc, the first key a is schema NOT NULL, the ROWNUM page skips the sort; result = rows of the control';
set trace on;
select /*+ recompile */ * from (select rownum rn, s.* from (select aa.a from rc aa where b > 0 order by aa.a) s) z where rn >= 0 + 1 and rn <= 0 + 10;
show trace;
set trace off;
select /*+ recompile */ * from (select rownum rn, s.* from (select aa.a from rc aa where b > 0 using index none order by aa.a) s) z where rn >= 0 + 1 and rn <= 0 + 10;

-- the IS NOT NULL term on the second key also rejects NULL, so the check of Case 2 proves b as well,
-- and Case 34 adds an OR on b so that only the IS NOT NULL check proves it
evaluate 'Case 28: t, WHERE b IS NOT NULL proves the second key NOT NULL, ORDER BY a skips the sort; result = rows of the control';
set trace on;
select a, b from t where b is not null order by a, b;
show trace;
set trace off;
select a, b from t where b is not null using index none order by a, b;

-- Case 29 is the positive control of Case 19 and 21, and Case 30 of Case 18: the same operators where NULL can never make the term true
evaluate 'Case 29: u, (a > 0) IS TRUE and (a > 2) IS FALSE reject NULL, ORDER BY a skips the sort; result = rows of the controls';
set trace on;
select a, b from u where (a > 0) is true order by a, b;
show trace;
select a, b from u where (a > 2) is false order by a, b;
show trace;
set trace off;
select a, b from u where (a > 0) is true using index none order by a, b;
select a, b from u where (a > 2) is false using index none order by a, b;

-- a set of one element is rewritten to a <> term, so Case 30 uses two elements to keep the NOT IN term
evaluate 'Case 30: u, a NOT IN a set that is not empty rejects NULL, ORDER BY a skips the sort; result = rows of the control';
set trace on;
select a, b from u where a not in {5, 6} order by a, b;
show trace;
set trace off;
select a, b from u where a not in {5, 6} using index none order by a, b;

evaluate 'Case 31: oa LEFT OUTER JOIN ob, (ob.j > 0) IS NOT TRUE keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where (ob.j > 0) is not true order by oa.i;

evaluate 'Case 32: oa LEFT OUTER JOIN ob, ob.j NOT IN an empty set literal keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where ob.j not in {} order by oa.i;

evaluate 'Case 33: oa LEFT OUTER JOIN ob, ob.j = ALL of an empty set literal keeps the padding rows 2 and 3';
select oa.i, ob.i, ob.j from oa left outer join ob on oa.i = ob.i
where ob.j = all {} order by oa.i;

-- unlike Case 28, the OR on b keeps the check of Case 2 from proving b, so only the IS NOT NULL term proves the second key
evaluate 'Case 34: t, WHERE b IS NOT NULL with an OR on b proves the second key only by the IS NOT NULL term, ORDER BY a skips the sort; result = rows of the control';
set trace on;
select a, b from t where b is not null and (b = 5 or a = 3) order by a, b;
show trace;
set trace off;
select a, b from t where b is not null and (b = 5 or a = 3) using index none order by a, b;

drop table if exists w, wn, ws, t, u, v, oa, ob, ra, rb, rc;

set system parameters 'dont_reuse_heap_file=default';
