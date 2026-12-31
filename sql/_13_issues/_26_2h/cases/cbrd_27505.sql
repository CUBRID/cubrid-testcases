/**
 *  This test case verifies CBRD-27505 : a single table CONNECT BY without an index on the child key runs its
 *  connect condition as a hash list scan also when the PRIOR key and the child key differ in type or in NUMERIC
 *  scale, since two exact numbers (SMALLINT, INT, BIGINT, NUMERIC) hash by value and two floating numbers
 *  (FLOAT, DOUBLE, MONETARY) by the DOUBLE they equal, as they are, and any other pair in one domain common
 *  to the pair, and must return the same rows as the single table plan (the NO_HASH_LIST_SCAN hint).
 *
 *  Every case prints the rows, levels and SYS_CONNECT_BY_PATH paths of the query, ordered by ORDER SIBLINGS BY,
 *  and then the rows of the same query with NO_HASH_LIST_SCAN, so that the two results must match row by row.
 *  The trace cases run the queries without the path column, so that each of them is compiled anew and its
 *  trace shows its plan.
 *
 *  Case 31 is the CONNECT BY of the issue description (merged from CBRD-27570): with a join, CONNECT BY runs
 *  as a hash list scan, and a NUMERIC expression PRIOR key and a NUMERIC column of another scale must find the
 *  same children as without it. Builds before CBRD-27583 hashed the two keys differently and lost every row at
 *  level 2. Its rows are ordered by the path, and the trace of each of the two queries shows which plan it ran.
 *
 *  Coverage:
 *    Case 1:  SMALLINT parent key, INT child key holding 100000
 *    Case 2:  INT parent key holding 70000, SMALLINT child key
 *    Case 3:  CHAR(3) parent key, VARCHAR(10) child key holding abcdef, longer than CHAR(3)
 *    Case 4:  BIGINT 9007199254740993 parent key, DOUBLE child key 9007199254740992 (equal as DOUBLE)
 *    Case 5:  DOUBLE parent key, BIGINT child keys
 *    Case 6:  NUMERIC(12,4) parent key, NUMERIC(10,2) child key
 *    Case 7:  NUMERIC(10,2) parent key, NUMERIC(12,4) child key, 1.0001 must not match 1
 *    Case 8:  NUMERIC expression on the child side, prior id = pid + 0
 *    Case 9:  NUMERIC expression on the parent side, prior id + 0 = pid
 *    Case 10: INT parent key, NUMERIC(10,2) child key
 *    Case 11: NUMERIC(10,2) parent key, INT child key
 *    Case 12: DOUBLE parent key, NUMERIC(20,2) child key
 *    Case 13: FLOAT parent key, DOUBLE child key
 *    Case 14: two keys, INT = BIGINT and SMALLINT = INT
 *    Case 15: INT parent key, VARCHAR child key holding abc, no START WITH row: no error.
 *             The child key is cast to DOUBLE, which the hash list scan would evaluate on every row,
 *             so this query keeps the single table plan.
 *    Case 16: as Case 15 with a NULL root key: no error
 *    Case 17: prior NUMERIC(3,0) = CAST(k AS NUMERIC(2,0)) with k holding 100, no START WITH row: no error.
 *             A cast written on the build side keeps the single table plan, since the hash list scan would
 *             evaluate it on every row.
 *    Case 18: prior VARCHAR = CAST(DOUBLE 1000.5 AS VARCHAR(2)), no START WITH row: no error
 *    Case 19: prior INT = CAST(DOUBLE AS INT) with START WITH rows
 *    Case 20: trace: Cases 1, 6 and 4 run as a hash list scan (SCAN (hash temp(m), ...)), Cases 15 and 17
 *             keep the single table plan (SCAN (table: ...) under CONNECTBY), Cases 8 and 9 run as a hash list scan
 *    Case 21: prior NUMERIC(14,0) = NUMERIC(18,4) with 14 digit keys. Two NUMERICs hash by value, so this
 *             query runs as a hash list scan.
 *    Case 22: prior NUMERIC(38,0) = NUMERIC(38,-5): a hash list scan for a negative scale too.
 *    Case 23: trace: Cases 21 and 22 run as a hash list scan
 *    Case 24: prior INT = INT and CAST(BIGINT 3000000000 AS INT) = 1, no START WITH row: no error. A side
 *             with a column paired with a constant is a build key too, so a cast there keeps the single table plan.
 *    Case 25: as Case 24 with the cast conjunct written first and START WITH rows
 *    Case 26: prior INT = INT and BIGINT = 1 without a cast
 *    Case 27: trace: Cases 24 and 25 keep the single table plan, Case 26 runs as a hash list scan
 *    Case 28: prior DATE = ENUM with the ENUM label a, no START WITH row: no error. The compiler casts the
 *             ENUM by its label to DATE, which can fail as a string cast does, so this query keeps the single table
 *             plan.
 *    Case 29: prior INT = ENUM with START WITH rows. An ENUM compared with a number takes its index, which
 *             does not fail, so this query runs as a hash list scan.
 *    Case 30: trace: Case 28 keeps the single table plan, Case 29 runs as a hash list scan
 *    Case 31: CONNECT BY over a join with db_root, prior ns + 0 = ns and prior nl + 0 = nl on NUMERIC(10,2)
 *             and NUMERIC(12,4) columns: the level 2 rows are there, the same as NO_HASH_LIST_SCAN.
 *             The trace shows SCAN (hash temp(m), ...) for the query and none for its twin.
 *    Case 32: host variables in the keys: prior SMALLINT = INT + a bind, and prior SMALLINT + a bind = INT + a bind
 *             with an INT and a DOUBLE value: the same rows as NO_HASH_LIST_SCAN. The trace shows
 *             SCAN (hash temp(m), ...) for each query and none for its twin.
 *    Case 33: the operand order of Cases 18 and 24 reversed, CAST(DOUBLE AS VARCHAR(2)) = prior VARCHAR and
 *             1 = CAST(BIGINT AS INT), no START WITH row: no error. The cast is on the build side in this order
 *             too, so the trace shows SCAN (table: ...) under CONNECTBY for both queries.
 */

drop table if exists hs_si, hs_is, hs_cv, hs_bd, hs_db, hs_na, hs_nb, hs_in, hs_ni, hs_dn, hs_fd, hs_mk, hs_iv, hs_ivn, hs_cg, hs_cp, hs_nl, hs_nq, hs_kc, hs_ke, hs_nj;

create table hs_si (id smallint, pid int, n int);
insert into hs_si values (1, null, 1), (2, 1, 2), (3, 100000, 3), (4, 2, 4);
create table hs_is (id int, pid smallint, n int);
insert into hs_is values (1, null, 1), (70000, 1, 2), (3, 1, 3), (4, 3, 4);
create table hs_cv (id char(3), pid varchar(10), n int);
insert into hs_cv values ('abc', null, 1), ('def', 'abc', 2), ('x', 'abcdef', 3), ('y', 'def', 4);
create table hs_bd (id bigint, pid double, n int);
insert into hs_bd values (9007199254740993, null, 1), (2, 9007199254740992, 2), (3, 2, 3);
create table hs_db (id double, pid bigint, n int);
insert into hs_db values (9007199254740992, null, 1), (2, 9007199254740993, 2), (3, 2, 3), (4, 9007199254740992, 4);
create table hs_na (id numeric(12,4), pid numeric(10,2), n int);
insert into hs_na values (1, null, 1), (2, 1, 2), (3, 2, 3), (4, 1.5, 4), (1.5, null, 5);
create table hs_nb (id numeric(10,2), pid numeric(12,4), n int);
insert into hs_nb values (1, null, 1), (2, 1.0, 2), (3, 2.0000, 3), (4, 1.0001, 4);
create table hs_in (id int, pid numeric(10,2), n int);
insert into hs_in values (1, null, 1), (2, 1.00, 2), (3, 1.50, 3), (4, 2, 4);
create table hs_ni (id numeric(10,2), pid int, n int);
insert into hs_ni values (1.00, null, 1), (2, 1, 2), (1.5, 2, 3), (3, 2, 4);
create table hs_dn (id double, pid numeric(20,2), n int);
insert into hs_dn values (1.5, null, 1), (2, 1.50, 2), (3, 2, 3), (4, 2.01, 4);
create table hs_fd (id float, pid double, n int);
insert into hs_fd values (0.5, null, 1), (0.1, 0.5, 2), (3, 0.1, 3), (4, 0.5, 4);
create table hs_mk (id int, pid bigint, g smallint, pg int, n int);
insert into hs_mk values (1, null, 1, 1, 1), (2, 1, 1, 2, 2), (3, 1, 1, 1, 3), (4, 2, 1, 1, 4), (5, 3, 1, 1, 5);
create table hs_iv (id int, pid varchar(10), n int);
insert into hs_iv values (1, null, 1), (2, '1', 2), (3, 'abc', 3);
create table hs_ivn (id int, pid varchar(10), n int);
insert into hs_ivn values (null, null, 1), (2, '1', 2), (3, 'abc', 3);
create table hs_cg (k numeric(3,0), d double, s varchar(10), n int);
insert into hs_cg values (100, 1000.5, 'x', 1), (5, 5, '5', 2);
create table hs_cp (id int, pid double, n int);
insert into hs_cp values (1, null, 1), (2, 1, 2), (3, 2, 3), (4, 1, 4);

create table hs_nl (id numeric(14,0), pid numeric(18,4), n int);
insert into hs_nl values (63427896765467,NULL,1),(57868758049228,63427896765467,2),(65998847102851,57868758049228,3),(1,65998847102851,4);

create table hs_nq (id numeric(38,0), pid numeric(38,-5), n int);
insert into hs_nq values (100000,NULL,1),(1200000,100000,2),(-500000,1200000,3),(7,-500000,4);

create table hs_kc (id int, pid int, k bigint, n int);
insert into hs_kc values (1, null, 10, 1), (2, 5, 3000000000, 2), (3, 1, 1, 3);

-- n 1 holds the label 'a', which does not convert to DATE; e's indexes: 'x' 1, 'y' 2, '2024-01-01' 3, 'a' 4
create table hs_ke (n int, id int, d date, e enum('x', 'y', '2024-01-01', 'a'));
insert into hs_ke values (1, 1, '2024-01-01', 'a'), (2, 2, '2024-01-02', 'x'), (3, 3, '2024-01-03', 'y'), (9, 9, '2024-01-09', '2024-01-01');

create table hs_nj (id int, p int, ns numeric(10,2), nl numeric(12,4));
insert into hs_nj values (1, 0, 3.00, 2.2500), (2, 1, 3.00, 2.2500), (3, 1, 1.50, 1.0000), (4, 2, 2.25, 0.5000), (5, 2, 2.25, 0.5000);


evaluate 'Case 1: prior smallint = int; 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_si start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_si start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 2: prior int = smallint; 4 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_is start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_is start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 3: prior char(3) = varchar(10); 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_cv start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_cv start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 4: prior bigint = double; 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_bd start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_bd start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 5: prior double = bigint; 4 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_db start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_db start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 6: prior numeric(12,4) = numeric(10,2); 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_na start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_na start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 7: prior numeric(10,2) = numeric(12,4); 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_nb start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_nb start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 8: prior numeric(12,4) = numeric(10,2) + 0; 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_na start with n = 1 connect by prior id = pid + 0 order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_na start with n = 1 connect by prior id = pid + 0 order siblings by n;


evaluate 'Case 9: prior numeric(10,2) + 0 = numeric(12,4); 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_nb start with n = 1 connect by prior id + 0 = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_nb start with n = 1 connect by prior id + 0 = pid order siblings by n;


evaluate 'Case 10: prior int = numeric(10,2); 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_in start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_in start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 11: prior numeric(10,2) = int; 4 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_ni start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_ni start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 12: prior double = numeric(20,2); 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_dn start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_dn start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 13: prior float = double; 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_fd start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_fd start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 14: prior int = bigint and prior smallint = int; 3 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_mk start with n = 1 connect by prior id = pid and prior g = pg order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_mk start with n = 1 connect by prior id = pid and prior g = pg order siblings by n;


evaluate 'Case 15: prior int = varchar holding abc, no START WITH row; 0 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_iv start with n = 99 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_iv start with n = 99 connect by prior id = pid order siblings by n;


evaluate 'Case 16: prior int = varchar holding abc, NULL root key; 1 row';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_ivn start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_ivn start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 17: prior numeric(3,0) = cast(k as numeric(2,0)) with k holding 100, no START WITH row; 0 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_cg start with n = 99 connect by prior k = cast(k as numeric(2,0)) order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_cg start with n = 99 connect by prior k = cast(k as numeric(2,0)) order siblings by n;


evaluate 'Case 18: prior varchar = cast(double 1000.5 as varchar(2)), no START WITH row; 0 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_cg start with n = 99 connect by prior s = cast(d as varchar(2)) order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_cg start with n = 99 connect by prior s = cast(d as varchar(2)) order siblings by n;


evaluate 'Case 19: prior int = cast(double as int); 4 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_cp start with n = 1 connect by prior id = cast(pid as int) order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_cp start with n = 1 connect by prior id = cast(pid as int) order siblings by n;


evaluate 'Case 20: trace of Cases 1, 6, 4 (hash temp), 15, 17 (single table plan) and 8, 9 (hash temp)';
set trace on;
select n, level lv from hs_si start with n = 1 connect by prior id = pid order siblings by n;
show trace;
select n, level lv from hs_na start with n = 1 connect by prior id = pid order siblings by n;
show trace;
select n, level lv from hs_bd start with n = 1 connect by prior id = pid order siblings by n;
show trace;
select n, level lv from hs_iv start with n = 99 connect by prior id = pid order siblings by n;
show trace;
select n, level lv from hs_cg start with n = 99 connect by prior k = cast(k as numeric(2,0)) order siblings by n;
show trace;
select n, level lv from hs_na start with n = 1 connect by prior id = pid + 0 order siblings by n;
show trace;
select n, level lv from hs_nb start with n = 1 connect by prior id + 0 = pid order siblings by n;
show trace;
set trace off;


evaluate 'Case 21: prior numeric(14,0) = numeric(18,4) with 14 digit keys; 4 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_nl start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_nl start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 22: prior numeric(38,0) = numeric(38,-5); 4 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_nq start with n = 1 connect by prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_nq start with n = 1 connect by prior id = pid order siblings by n;


evaluate 'Case 23: trace of Cases 21 and 22 (hash temp)';
set trace on;
select n, level lv from hs_nl start with n = 1 connect by prior id = pid order siblings by n;
show trace;
select n, level lv from hs_nq start with n = 1 connect by prior id = pid order siblings by n;
show trace;
set trace off;


evaluate 'Case 24: prior int = int and cast(bigint 3000000000 as int) = 1, no START WITH row; 0 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 99 connect by prior id = pid and cast(k as int) = 1 order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 99 connect by prior id = pid and cast(k as int) = 1 order siblings by n;


evaluate 'Case 25: cast(bigint 3000000000 as int) = 1 and prior int = int; 2 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 1 connect by cast(k as int) = 1 and prior id = pid order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 1 connect by cast(k as int) = 1 and prior id = pid order siblings by n;


evaluate 'Case 26: prior int = int and bigint = 1; 2 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 1 connect by prior id = pid and k = 1 order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 1 connect by prior id = pid and k = 1 order siblings by n;


evaluate 'Case 27: trace of Cases 24, 25 (single table plan) and 26 (hash temp)';
set trace on;
select n, level lv from hs_kc start with n = 99 connect by prior id = pid and cast(k as int) = 1 order siblings by n;
show trace;
select n, level lv from hs_kc start with n = 1 connect by cast(k as int) = 1 and prior id = pid order siblings by n;
show trace;
select n, level lv from hs_kc start with n = 1 connect by prior id = pid and k = 1 order siblings by n;
show trace;
set trace off;


evaluate 'Case 28: prior date = enum with the label a, no START WITH row; 0 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_ke start with n = 99 connect by prior d = e order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_ke start with n = 99 connect by prior d = e order siblings by n;


evaluate 'Case 29: prior int = enum (its index); 4 rows';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_ke start with n = 1 connect by prior id = e order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_ke start with n = 1 connect by prior id = e order siblings by n;


evaluate 'Case 30: trace of Cases 28 (single table plan) and 29 (hash temp)';
set trace on;
select n, level lv from hs_ke start with n = 99 connect by prior d = e order siblings by n;
show trace;
select n, level lv from hs_ke start with n = 1 connect by prior id = e order siblings by n;
show trace;
set trace off;


evaluate 'Case 31: connect by over a join, prior numeric(10,2) + 0 = numeric(10,2) and prior numeric(12,4) + 0 = numeric(12,4); 9 rows';
set trace on;
select level lv, sys_connect_by_path(x.id, '/') pth from hs_nj x, db_root r start with x.id > 0 connect by nocycle prior x.ns + 0 = x.ns and prior x.nl + 0 = x.nl order by 2;
show trace;
select /*+ NO_HASH_LIST_SCAN */ level lv, sys_connect_by_path(x.id, '/') pth from hs_nj x, db_root r start with x.id > 0 connect by nocycle prior x.ns + 0 = x.ns and prior x.nl + 0 = x.nl order by 2;
show trace;
set trace off;


evaluate 'Case 32: prior smallint = int + bind, prior smallint + bind = int + bind; 3 rows each';
set trace on;
prepare st_child from 'select n, level lv, sys_connect_by_path(n, ''/'') pth from hs_si start with n = 1 connect by prior id = pid + ? order siblings by n';
execute st_child using 0;
show trace;
prepare st_child_twin from 'select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, ''/'') pth from hs_si start with n = 1 connect by prior id = pid + ? order siblings by n';
execute st_child_twin using 0;
show trace;
deallocate prepare st_child;
deallocate prepare st_child_twin;
prepare st_both from 'select n, level lv, sys_connect_by_path(n, ''/'') pth from hs_si start with n = 1 connect by prior id + ? = pid + ? order siblings by n';
execute st_both using 0, 0e0;
show trace;
prepare st_both_twin from 'select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, ''/'') pth from hs_si start with n = 1 connect by prior id + ? = pid + ? order siblings by n';
execute st_both_twin using 0, 0e0;
show trace;
deallocate prepare st_both;
deallocate prepare st_both_twin;
set trace off;


evaluate 'Case 33: cast(double as varchar(2)) = prior varchar, and 1 = cast(bigint as int), no START WITH row; 0 rows each';
select n, level lv, sys_connect_by_path(n, '/') pth from hs_cg start with n = 99 connect by cast(d as varchar(2)) = prior s order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_cg start with n = 99 connect by cast(d as varchar(2)) = prior s order siblings by n;
select n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 99 connect by prior id = pid and 1 = cast(k as int) order siblings by n;
select /*+ NO_HASH_LIST_SCAN */ n, level lv, sys_connect_by_path(n, '/') pth from hs_kc start with n = 99 connect by prior id = pid and 1 = cast(k as int) order siblings by n;
set trace on;
select n, level lv from hs_cg start with n = 99 connect by cast(d as varchar(2)) = prior s order siblings by n;
show trace;
select n, level lv from hs_kc start with n = 99 connect by prior id = pid and 1 = cast(k as int) order siblings by n;
show trace;
set trace off;


drop table hs_si, hs_is, hs_cv, hs_bd, hs_db, hs_na, hs_nb, hs_in, hs_ni, hs_dn, hs_fd, hs_mk, hs_iv, hs_ivn, hs_cg, hs_cp, hs_nl, hs_nq, hs_kc, hs_ke, hs_nj;
