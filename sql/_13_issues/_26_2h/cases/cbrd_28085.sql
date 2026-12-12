/**
 *  This test case verifies CBRD-28085: CASE and DECODE results with a wrong precision or type when a branch is cast
 *  to the result type
 *
 *  The result precision of a CASE or DECODE was computed from the ELSE before its cast to the result type, so a
 *  JSON or ENUM ELSE left the result at the VARCHAR(n) of the THEN and the value overflowed or was cut. A continued
 *  case whose THEN is NULL kept the type of its own branches while its ELSE was cast, so constant folding or a
 *  second typing of the CASE failed or took a wrong type. The cases select the ELSE or a branch after a NULL THEN,
 *  compare a CASE with a NULL THEN to the same CASE without it, and check the result column types with CREATE
 *  TABLE AS SELECT and typeof.
 *
 *  Coverage:
 *    Case 1:  a VARCHAR THEN and a JSON ELSE return the whole JSON value - CASE, DECODE, two WHEN, a false WHEN
 *    Case 2:  a VARCHAR(3) THEN and an ENUM ELSE return the whole ENUM value
 *    Case 3:  VARCHAR with CHAR, JSON or ENUM and VARBIT with BIT give a variable length column in either order,
 *             same kinds keep their length
 *    Case 4:  a NULL THEN before a JSON ELSE - a middle NULL, a false WHEN, no ELSE, two NULLs, DECODE, CTAS columns
 *    Case 5:  a NULL THEN between a TIME or TIMESTAMP THEN and an INT ELSE is folded as the CASE without it
 *    Case 6:  a NULL THEN between a JSON THEN and a BIT ELSE gives the CASE without it, also in a view
 *    Case 7:  a NULL THEN with CHAR, SMALLINT and MONETARY branches gives DOUBLE, as the CASE without the NULL THEN
 *    Case 8:  a prepared CASE with a bound WHEN value returns the whole JSON ELSE
 */

drop view if exists v_case;
drop table if exists t_case, t_ctas, t_ctas_json, t_ctas_null;

create table t_case (k varchar(10), v varchar(10), v3 varchar(3), c char(5), j json, e enum('abcdefghijkl', 'x'),
                     ti time, ts timestamp, i int, b bit(8), vb bit varying(16), si smallint, m monetary);
insert into t_case values ('a', 'a', 'abc', 'abcde', '{"key":"0123456789abcdef"}', 'abcdefghijkl',
                           time'10:00:00', timestamp'2020-01-01 10:00:00', 1, X'AB', X'CDEF', 3, 5);

-- k is a in the only row: a WHEN on another value is false
evaluate 'Case 1: a VARCHAR THEN and a JSON ELSE return the whole JSON value';
select case when k = 'q' then v else j end from t_case;
select decode (k, 'q', v, j) from t_case;
select case when k = 'q' then v when k = 'z' then v else j end from t_case;
select case when k = 'q' then v when 1 = 0 then v else j end from t_case;

evaluate 'Case 2: a VARCHAR(3) THEN and an ENUM ELSE return the whole ENUM value';
select case when k = 'q' then v3 else e end from t_case;
select decode (k, 'q', v3, e) from t_case;

evaluate 'Case 3: VARCHAR with CHAR, JSON or ENUM and VARBIT with BIT give a variable length result in either order';
create table t_ctas as
select case when k = 'q' then v else c end r_vc, case when k = 'q' then c else v end r_cv,
       case when k = 'q' then v else v3 end r_vv, case when k = 'q' then c else c end r_cc,
       case when k = 'q' then vb else b end r_vbb, case when k = 'q' then b else vb end r_bvb
from t_case;
select attr_name, data_type, prec from db_attribute where class_name = 't_ctas' order by def_order;
select * from t_ctas;
create table t_ctas_json as
select case when k = 'q' then v else j end r_vj, case when k = 'q' then j else v end r_jv,
       case when k = 'q' then v3 else e end r_ve, case when k = 'q' then e else v3 end r_ev
from t_case;
select attr_name, data_type, prec from db_attribute where class_name = 't_ctas_json' order by def_order;
select * from t_ctas_json;

evaluate 'Case 4: a NULL THEN before a JSON ELSE returns the whole JSON value';
select case when k = 'q' then v when k = 'z' then null else j end from t_case;
select case when k = 'q' then v when 1 = 0 then null else j end from t_case;
select case when k = 'q' then v when k = 'z' then null when k = 'a' then j end from t_case;
select case when k = 'q' then v when k = 'z' then null when k = 'y' then null else j end from t_case;
select decode (k, 'q', v, 'z', null, j) from t_case;
create table t_ctas_null as
select case when k = 'q' then v when k = 'z' then null else j end r_null,
       case when k = 'q' then v when k = 'z' then null when k = 'y' then null else j end r_nulls,
       case when k = 'q' then v when k = 'z' then null when k = 'a' then j end r_noelse,
       decode (k, 'q', v, 'z', null, j) r_decode
from t_case;
select attr_name, data_type, prec from db_attribute where class_name = 't_ctas_null' order by def_order;
select * from t_ctas_null;

-- the last query of each pair is the CASE without the NULL THEN
-- the INT ELSE cast to TIMESTAMP depends on the time zone of the session, Asia/Seoul under CTP
evaluate 'Case 5: a NULL THEN between a TIME or TIMESTAMP THEN and an INT ELSE is folded as the CASE without it';
select case when k = 'q' then ti when 1 = 0 then null else i end from t_case;
select case when k = 'q' then ti else i end from t_case;
select case when k = 'q' then ts when 1 = 0 then null else i end from t_case;
select case when k = 'q' then ts else i end from t_case;

evaluate 'Case 6: a NULL THEN between a JSON THEN and a BIT ELSE gives the CASE without it, also in a view';
select case when k = 'q' then j when k = 'z' then null else b end from t_case;
select case when k = 'q' then j when 1 = 0 then null else b end from t_case;
select case when k = 'q' then j else b end from t_case;
create view v_case as select case when k = 'q' then j when k = 'z' then null else b end x from t_case;
select * from v_case;

evaluate 'Case 7: a NULL THEN with CHAR, SMALLINT and MONETARY branches gives DOUBLE; result = double';
select typeof (case when k = 'q' then c when k = 'y' then null when k = 'z' then si else m end),
       case when k = 'q' then c when k = 'y' then null when k = 'z' then si else m end,
       typeof (case when k = 'q' then c when k = 'z' then si else m end)
from t_case;

evaluate 'Case 8: a prepared CASE with a bound WHEN value returns the whole JSON ELSE';
prepare q_case from 'select case when k = ? then v else j end from t_case';
execute q_case using 'q';
prepare q_case_null from 'select case when k = ? then v when k = ? then null else j end from t_case';
execute q_case_null using 'q', 'z';
deallocate prepare q_case;
deallocate prepare q_case_null;

drop view v_case;
drop table t_case, t_ctas, t_ctas_json, t_ctas_null;
