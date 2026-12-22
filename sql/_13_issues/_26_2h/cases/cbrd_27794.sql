/**
 *  This test case verifies CBRD-27794: an outer join must not be eliminated when the ON
 *  condition converts the unique column so that distinct values become equal.
 *
 *  Coverage:
 *    Case 1-8, 15, 19, 21-23: a conversion that can merge distinct values: the join is kept
 *    Case 9-13, 16-18:        an exact conversion that keeps every value distinct: the join
 *                             is eliminated
 *    Case 14:                 CBRD-26415 reproduction, a MOD() join condition, unrelated to
 *                             elimination
 *    Case 20:                 a host variable compiled with each bind - bigint eliminates the
 *                             join, double keeps it
 *    Case 24-25:              a prepared plan compiled once without bind values keeps the
 *                             join for every bind
 *    Case 26:                 a host variable bound to a varchar unique column's own domain
 *                             compares as a string regardless of the bind's own type: the
 *                             join is eliminated for both an int and a string bind
 */

-- every query except Case 24-25 uses /*+ recompile */: Case 20 reuses one PREPAREd statement
-- across binds of different types, and only a fresh compile per execution reflects each bind type
-- Case 24-25 leave recompile out on purpose, to check a plan compiled once and reused
-- each query pairs with the same query under the NO_ELIMINATE_JOIN hint, except Case 14, which
-- reproduces CBRD-26415 and does not test elimination

drop table if exists ro, ru, tbl, rn, rk, rt, rq, rc, rw, rv;
create table ro (k int, ks varchar(10), kd double, ke double, kn numeric(10,1), kci varchar(10) collate utf8_en_ci, kb bigint);
create table ru (code varchar(10) unique, n int unique, b bigint unique, d double unique, nm numeric(10,2) unique, cs varchar(10) collate utf8_bin unique, cd varchar(10) unique);
insert into ro values (7, '7', 9007199254740992, 1, 1.2, 'a', 1);
insert into ro values (8, '8', 1, 2, 1.3, 'b', 2);
insert into ru values ('7', 7, 9007199254740993, 1e-20, 1.24, 'a', 'a');
insert into ru values ('07', 8, 9007199254740992, 0, 1.15, 'A', 'A');
insert into ru values ('8', 9, 2, 5, 1.31, 'b', 'b');

-- The right-hand table must NOT be removed
evaluate 'Case 1: varchar unique + 0 = int; the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.code + 0 = o.k;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.code + 0 = o.k;

evaluate 'Case 2: varchar unique = int (implicit cast); the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.code = o.k;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.code = o.k;

evaluate 'Case 3: varchar unique + 0 = constant; the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.code + 0 = 7;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.code + 0 = 7;

evaluate 'Case 4: bigint unique = double; the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.b = o.kd;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.b = o.kd;

evaluate 'Case 5: double unique + 1 = double; the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.d + 1 = o.ke;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.d + 1 = o.ke;

evaluate 'Case 6: utf8_bin unique = utf8_en_ci; the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.cs = o.kci;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.cs = o.kci;

evaluate 'Case 7: utf8_bin unique || x = utf8_en_ci || x; the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.cs || 'x' = o.kci || 'x';
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.cs || 'x' = o.kci || 'x';

evaluate 'Case 8: default collation unique = utf8_en_ci; the join is kept';
select /*+ recompile */ count(*) from ro o left join ru u on u.cd = o.kci;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.cd = o.kci;

-- Same type or exact conversion: the right-hand table can be removed
evaluate 'Case 9: int unique + 1 = int; the join is eliminated';
select /*+ recompile */ count(*) from ro o left join ru u on u.n + 1 = o.k;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.n + 1 = o.k;

evaluate 'Case 10: varchar unique || x = varchar || x; the join is eliminated';
select /*+ recompile */ count(*) from ro o left join ru u on u.code || 'x' = o.ks || 'x';
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.code || 'x' = o.ks || 'x';

evaluate 'Case 11: numeric unique + 0 = numeric; the join is eliminated';
select /*+ recompile */ count(*) from ro o left join ru u on u.nm + 0 = o.kn;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.nm + 0 = o.kn;

evaluate 'Case 12: int unique = varchar (the varchar side is cast); the join is eliminated';
select /*+ recompile */ count(*) from ro o left join ru u on u.n = o.ks;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.n = o.ks;

evaluate 'Case 13: bigint unique = bigint; the join is eliminated';
select /*+ recompile */ count(*) from ro o left join ru u on u.b = o.kb;
select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.b = o.kb;

-- CBRD-26415 reproduction
create table tbl (cola int, colb int);
create unique index idx on tbl (cola, colb);
insert into tbl values (1, 1), (1, 2), (1, 3), (1, 4), (1, 5), (1, null);
evaluate 'Case 14: mod (CBRD-26415 reproduction, not a test of elimination)';
select /*+ recompile */ count(*) from tbl a left outer join tbl b on a.colb = mod(b.colb, 3) and a.cola = b.cola;

evaluate 'Case 15: numeric(38,38) unique + 38 digits = numeric(38,0) (rounded sum); the join is kept';
create table rn (n numeric(38,38) unique);
insert into rn values (0.0001), (0.0002);
create table rk (k numeric(38,0));
insert into rk values (10000000000000000000000000000000000000);
select /*+ recompile */ count(*) from rk o left join rn u on u.n + 10000000000000000000000000000000000000 = o.k;
select /*+ recompile no_eliminate_join */ count(*) from rk o left join rn u on u.n + 10000000000000000000000000000000000000 = o.k;

-- Conversions that keep every value: the right-hand table can be removed, except INT to FLOAT
create table rt (dte date unique, f float unique, s smallint unique, i int unique);
create table rq (kdt datetime, kd double, kf float);
insert into rt values (date'2020-01-01', 0.1, 1, 16777216);
insert into rt values (date'2020-01-02', 0.2, 2, 16777217);
insert into rq values (datetime'2020-01-01 00:00:00', cast(cast(0.1 as float) as double), 16777216);
insert into rq values (datetime'2020-01-02 00:00:00', 2, 2);

evaluate 'Case 16: date unique = datetime; the join is eliminated';
select /*+ recompile */ count(*) from rq o left join rt u on u.dte = o.kdt;
select /*+ recompile no_eliminate_join */ count(*) from rq o left join rt u on u.dte = o.kdt;

evaluate 'Case 17: float unique = double; the join is eliminated';
select /*+ recompile */ count(*) from rq o left join rt u on u.f = o.kd;
select /*+ recompile no_eliminate_join */ count(*) from rq o left join rt u on u.f = o.kd;

evaluate 'Case 18: smallint unique = float; the join is eliminated';
select /*+ recompile */ count(*) from rq o left join rt u on u.s = o.kf;
select /*+ recompile no_eliminate_join */ count(*) from rq o left join rt u on u.s = o.kf;

evaluate 'Case 19: int unique = float (2^24 and 2^24 + 1 are equal as float); the join is kept';
select /*+ recompile */ count(*) from rq o left join rt u on u.i = o.kf;
select /*+ recompile no_eliminate_join */ count(*) from rq o left join rt u on u.i = o.kf;

-- none of the cases above binds a value: this is the first one that does
evaluate 'Case 20: a host variable bound as bigint, then double, then bigint again; the join is kept only while bound as double';
--@queryplan
prepare q1 from 'select /*+ recompile */ count(*) from ro o left join ru u on u.b = ?';
--@queryplan
execute q1 using 9007199254740992;
--@queryplan
execute q1 using 9.007199254740992e15;
--@queryplan
execute q1 using 9007199254740992;
deallocate prepare q1;
--@queryplan
prepare q1b from 'select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.b = ?';
--@queryplan
execute q1b using 9007199254740992;
--@queryplan
execute q1b using 9.007199254740992e15;
--@queryplan
execute q1b using 9007199254740992;
deallocate prepare q1b;

evaluate 'Case 21: a bind value inside the expression on the column side, not a literal; the join is kept';
--@queryplan
prepare q2 from 'select /*+ recompile */ count(*) from ro o left join ru u on u.code + ? = o.k';
--@queryplan
execute q2 using 0;
deallocate prepare q2;
--@queryplan
prepare q2b from 'select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.code + ? = o.k';
--@queryplan
execute q2b using 0;
deallocate prepare q2b;

-- a composite unique key whose comparison converts only the second column
create table rc (a int, b varchar(10), unique(a, b));
create table rw (k int, kv int);
insert into rc values (1, '7'), (1, '07');
insert into rw values (1, 7);
evaluate 'Case 22: a composite unique key whose comparison converts only one column; the join is kept';
select /*+ recompile */ count(*) from rw o left join rc u on u.a = o.k and u.b + 0 = o.kv;
select /*+ recompile no_eliminate_join */ count(*) from rw o left join rc u on u.a = o.k and u.b + 0 = o.kv;

-- Case 1-3 convert the varchar column to a number; this converts it to a datetime instead
create table rv (dte varchar(10) unique);
insert into rv values ('2020-01-01'), ('2020-1-1'), ('01/01/2020');
evaluate 'Case 23: varchar unique compared with a datetime column, three string forms of one date; the join is kept';
select /*+ recompile */ count(*) from rq o left join rv u on u.dte = o.kdt;
select /*+ recompile no_eliminate_join */ count(*) from rq o left join rv u on u.dte = o.kdt;

-- Case 20 forces a fresh compile every execution; this reuses one compiled plan instead
evaluate 'Case 24: same as Case 20 but without recompile, so the plan compiles once; the join still stays kept on every bind';
--@queryplan
prepare q3 from 'select count(*) from ro o left join ru u on u.b = ?';
--@queryplan
execute q3 using 9007199254740992;
--@queryplan
execute q3 using 9.007199254740992e15;
--@queryplan
execute q3 using 9007199254740992;
deallocate prepare q3;
--@queryplan
prepare q3b from 'select /*+ no_eliminate_join */ count(*) from ro o left join ru u on u.b = ?';
--@queryplan
execute q3b using 9007199254740992;
--@queryplan
execute q3b using 9.007199254740992e15;
--@queryplan
execute q3b using 9007199254740992;
deallocate prepare q3b;

evaluate 'Case 25: same as Case 24 with the double bind first; the join is kept for every bind';
--@queryplan
prepare q4 from 'select count(*) from ro o left join ru u on u.b = ?';
--@queryplan
execute q4 using 9.007199254740992e15;
--@queryplan
execute q4 using 9007199254740992;
deallocate prepare q4;
--@queryplan
prepare q4b from 'select /*+ no_eliminate_join */ count(*) from ro o left join ru u on u.b = ?';
--@queryplan
execute q4b using 9.007199254740992e15;
--@queryplan
execute q4b using 9007199254740992;
deallocate prepare q4b;

-- a host variable compared with a varchar unique column is bound to the column's own
-- expected domain (varchar) before qo_eq_keeps_distinct sees it, so an int bind compares
-- as a string here too: the join is eliminated for both binds, and neither matches '07'
evaluate 'Case 26: a host variable compared with a varchar unique column, bound as int, then as a string; the join is eliminated either way';
--@queryplan
prepare q5 from 'select /*+ recompile */ count(*) from ro o left join ru u on u.code = ?';
--@queryplan
execute q5 using 7;
--@queryplan
execute q5 using '7';
deallocate prepare q5;
--@queryplan
prepare q5b from 'select /*+ recompile no_eliminate_join */ count(*) from ro o left join ru u on u.code = ?';
--@queryplan
execute q5b using 7;
--@queryplan
execute q5b using '7';
deallocate prepare q5b;

drop table ro, ru, tbl, rn, rk, rt, rq, rc, rw, rv;
