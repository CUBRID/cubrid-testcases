/**
 *  This test case verifies CBRD-29017: AND and OR of PL/CSQL return NULL when an operand is NULL
 *  even if the other operand decides the result
 *
 *  Before the fix, AND and OR of PL/CSQL returned NULL whenever an operand was NULL, and BETWEEN
 *  returned NULL whenever the value or a bound was NULL. Now FALSE AND NULL is FALSE, TRUE OR NULL
 *  is TRUE, and BETWEEN is the AND of its two comparisons, as in SQL.
 *  The functions of Case 2, Case 4 to Case 6, Case 8 and Case 9 print TRUE, FALSE and NULL as T, F
 *  and N. The function of Case 1 prints them in full, and SQL prints them as 1, 0 and null.
 *
 *  With the fix, a NULL operand no longer hides two problems that review found, so the fix also
 *  covers them. BETWEEN, IN and CASE compare CHAR values with NULL operands among them as CHAR
 *  values, ignoring trailing spaces, as they do when all the operands are CHAR. BETWEEN compares
 *  DOUBLE and FLOAT values as numbers, so -0.0 is in the range from 0.0, as in SQL.
 *
 *  Coverage:
 *    Case 1:  the repro of the issue - FALSE AND NULL, NULL AND FALSE, TRUE OR NULL, NULL OR TRUE
 *    Case 2:  truth tables of AND, OR, NOT of AND and NOT of OR over TRUE, FALSE and NULL
 *    Case 3:  conditions of IF and WHILE that hold a NULL operand of OR or AND
 *    Case 4:  BETWEEN and NOT BETWEEN with a NULL value or a NULL bound, for 12 types
 *    Case 5:  BETWEEN and NOT BETWEEN of BOOLEAN with a NULL value or a NULL bound
 *    Case 6:  BETWEEN and NOT BETWEEN of operands of different types, compared with a run-time type conversion
 *    Case 7:  SQL gives the same results as Case 1 and Case 4
 *    Case 8:  BETWEEN, IN, a CASE expression and a CASE statement over CHAR(2) and CHAR(1) values with a NULL operand,
 *             and the same expressions in SQL
 *    Case 9:  BETWEEN and NOT BETWEEN of DOUBLE and FLOAT -0.0 with the bounds 0.0 and -0.0, and the same in SQL
 */

evaluate 'Case 1: FALSE AND NULL is FALSE and TRUE OR NULL is TRUE in both orders';
create or replace function f_29017_repro() return varchar as
    v_true  boolean := true;
    v_false boolean := false;
    v_null  boolean := null;

    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'NULL' when b then 'TRUE' else 'FALSE' end;
    end;
begin
    return to_str(v_false and v_null) || ', ' || to_str(v_null and v_false) || ', '
        || to_str(v_true or v_null) || ', ' || to_str(v_null or v_true);
end;
select f_29017_repro() as r from db_root;

evaluate 'Case 2: truth tables - the left operand goes T, F, N in the outer loop and the right operand in the inner loop';
-- val() uses IF, not a CASE expression: a CASE expression with TRUE or FALSE results fails when it returns NULL (CBRD-29200)
create or replace function f_29017_truth_table(op varchar) return varchar as
    res varchar := '';
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
    function val(i int) return boolean as
    begin
        if i = 1 then
            return true;
        elsif i = 2 then
            return false;
        end if;
        return null;
    end;
begin
    for i in 1 .. 3 loop
        for j in 1 .. 3 loop
            res := res || case op
                when 'and'     then to_str(val(i) and val(j))
                when 'or'      then to_str(val(i) or val(j))
                when 'not and' then to_str(not (val(i) and val(j)))
                when 'not or'  then to_str(not (val(i) or val(j)))
            end;
        end loop;
    end loop;
    return res;
end;
select f_29017_truth_table('and') as r_and, f_29017_truth_table('or') as r_or,
       f_29017_truth_table('not and') as r_not_and, f_29017_truth_table('not or') as r_not_or from db_root;

evaluate 'Case 3: IF takes TRUE OR NULL and NOT (FALSE AND NULL) as TRUE, and WHILE runs while NULL OR i < 2 is TRUE';
create or replace function f_29017_branch() return varchar as
    v_true  boolean := true;
    v_false boolean := false;
    v_null  boolean := null;
    i int := 0;
    res varchar := '';
begin
    if v_true or v_null then res := res || 'A1 '; else res := res || 'A0 '; end if;
    if v_null or v_true then res := res || 'B1 '; else res := res || 'B0 '; end if;
    if not (v_false and v_null) then res := res || 'C1 '; else res := res || 'C0 '; end if;
    if not (v_null and v_false) then res := res || 'D1 '; else res := res || 'D0 '; end if;
    while v_null or i < 2 loop
        i := i + 1;
    end loop;
    return res || 'W' || i;
end;
select f_29017_branch() as r from db_root;

evaluate 'Case 4: with lo < v < hi and n NULL - v between hi and n, v between n and lo, v between lo and n, v between n and hi,';
evaluate 'Case 4: n between lo and hi, v not between hi and n, v not between n and hi';
create or replace function f_29017_between_short() return varchar as
    lo short := 3;
    v  short := 5;
    hi short := 7;
    n  short := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_short() as r_short from db_root;
create or replace function f_29017_between_int() return varchar as
    lo int := 3;
    v  int := 5;
    hi int := 7;
    n  int := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_int() as r_int from db_root;
create or replace function f_29017_between_bigint() return varchar as
    lo bigint := 3;
    v  bigint := 5;
    hi bigint := 7;
    n  bigint := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_bigint() as r_bigint from db_root;
create or replace function f_29017_between_numeric() return varchar as
    lo numeric(5,1) := 3.5;
    v  numeric(5,1) := 5.7;
    hi numeric(5,1) := 7.9;
    n  numeric(5,1) := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_numeric() as r_numeric from db_root;
create or replace function f_29017_between_float() return varchar as
    lo float := 3.5;
    v  float := 5.7;
    hi float := 7.9;
    n  float := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_float() as r_float from db_root;
create or replace function f_29017_between_double() return varchar as
    lo double := 3.5;
    v  double := 5.7;
    hi double := 7.9;
    n  double := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_double() as r_double from db_root;
create or replace function f_29017_between_varchar() return varchar as
    lo varchar := 'abc';
    v  varchar := 'def';
    hi varchar := 'ghi';
    n  varchar := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_varchar() as r_varchar from db_root;
create or replace function f_29017_between_char() return varchar as
    lo char(3) := 'abc';
    v  char(3) := 'def';
    hi char(3) := 'ghi';
    n  char(3) := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_char() as r_char from db_root;
create or replace function f_29017_between_date() return varchar as
    lo date := date'2013-10-09';
    v  date := date'2013-10-10';
    hi date := date'2013-10-11';
    n  date := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_date() as r_date from db_root;
create or replace function f_29017_between_time() return varchar as
    lo time := time'01:02:03';
    v  time := time'01:02:04';
    hi time := time'01:02:05';
    n  time := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_time() as r_time from db_root;
create or replace function f_29017_between_datetime() return varchar as
    lo datetime := datetime'2013-10-09 01:02:03.456';
    v  datetime := datetime'2013-10-09 01:02:04.456';
    hi datetime := datetime'2013-10-09 01:02:05.456';
    n  datetime := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_datetime() as r_datetime from db_root;
create or replace function f_29017_between_timestamp() return varchar as
    lo timestamp := timestamp'2013-10-09 01:02:03';
    v  timestamp := timestamp'2013-10-09 01:02:04';
    hi timestamp := timestamp'2013-10-09 01:02:05';
    n  timestamp := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between hi and n) || ' ' || to_str(v between n and lo) || ' '
        || to_str(v between lo and n) || ' ' || to_str(v between n and hi) || ' '
        || to_str(n between lo and hi) || ' ' || to_str(v not between hi and n) || ' '
        || to_str(v not between n and hi);
end;
select f_29017_between_timestamp() as r_timestamp from db_root;

evaluate 'Case 5: false between true and n, true between n and false, true between false and n, false between n and true,';
evaluate 'Case 5: n between false and true, false not between true and n, true not between n and true';
create or replace function f_29017_between_boolean() return varchar as
    t boolean := true;
    f boolean := false;
    n boolean := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(f between t and n) || ' ' || to_str(t between n and f) || ' '
        || to_str(t between f and n) || ' ' || to_str(f between n and t) || ' '
        || to_str(n between f and t) || ' ' || to_str(f not between t and n) || ' '
        || to_str(t not between n and t);
end;
select f_29017_between_boolean() as r_boolean from db_root;

evaluate 'Case 6: the 7 expressions of Case 4 with an INT value and BIGINT and DOUBLE bounds, and with a DATE value and VARCHAR and DATETIME bounds';
-- the pairs of operand types have different common types, so BETWEEN compares them with a run-time type conversion
create or replace function f_29017_between_mixed_num() return varchar as
    v    int := 5;
    n    int := null;
    b_lo bigint := 3;
    b_hi bigint := 7;
    b_n  bigint := null;
    d_lo double := 3.5;
    d_hi double := 7.9;
    d_n  double := null;
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between b_hi and d_n) || ' ' || to_str(v between b_n and d_lo) || ' '
        || to_str(v between b_lo and d_n) || ' ' || to_str(v between b_n and d_hi) || ' '
        || to_str(n between b_lo and d_hi) || ' ' || to_str(v not between b_hi and d_n) || ' '
        || to_str(v not between b_n and d_hi);
end;
create or replace function f_29017_between_mixed_date() return varchar as
    v    date := date'2013-10-10';
    n    date := null;
    s_lo varchar := '2013-10-09';
    s_n  varchar := null;
    t_lo datetime := datetime'2013-10-09 00:00:00';
    t_hi datetime := datetime'2013-10-11 00:00:00';
    function to_str(b boolean) return varchar as
    begin
        return case when b is null then 'N' when b then 'T' else 'F' end;
    end;
begin
    return to_str(v between t_hi and s_n) || ' ' || to_str(v between s_n and t_lo) || ' '
        || to_str(v between t_lo and s_n) || ' ' || to_str(v between s_n and t_hi) || ' '
        || to_str(n between s_lo and t_hi) || ' ' || to_str(v not between t_hi and s_n) || ' '
        || to_str(v not between s_n and t_hi);
end;
select f_29017_between_mixed_num() as r_mixed_num, f_29017_between_mixed_date() as r_mixed_date from db_root;

evaluate 'Case 7: SQL - the 4 expressions of Case 1, then the 7 expressions of Case 4 with INT 3, 5, 7';
select (1 = 0 and null) as a1, (null and 1 = 0) as a2, (1 = 1 or null) as o1, (null or 1 = 1) as o2 from db_root;
select (5 between 7 and null) as b1, (5 between null and 3) as b2, (5 between 3 and null) as b3, (5 between null and 7) as b4,
       (null between 3 and 7) as b5, (5 not between 7 and null) as b6, (5 not between null and 7) as b7 from db_root;

evaluate 'Case 8: with a = CHAR(2) a, b = CHAR(1) a and a2 = CHAR(2) b - a between null and b, a not between null and b,';
evaluate 'Case 8: null between b and a, a between b and null, a2 between null and b, then a in (null, b), a not in (null, b),';
evaluate 'Case 8: a2 in (null, b), then a CASE expression and a CASE statement on a with WHEN null and WHEN b';
-- a CHAR(2) variable holds a with a trailing space, and CHAR comparisons ignore it, so a = b is TRUE
create or replace function f_29017_char_null() return varchar as
    a  char(2) := 'a';
    b  char(1) := 'a';
    a2 char(2) := 'b';
    res varchar;
    function to_str(x boolean) return varchar as
    begin
        if x is null then
            return 'N';
        elsif x then
            return 'T';
        end if;
        return 'F';
    end;
begin
    res := to_str(a between null and b) || to_str(a not between null and b) || to_str(null between b and a)
        || to_str(a between b and null) || to_str(a2 between null and b) || ' '
        || to_str(a in (null, b)) || to_str(a not in (null, b)) || to_str(a2 in (null, b)) || ' '
        || case a when null then 'X' when b then 'B' else 'E' end;
    case a
        when null then res := res || 'X';
        when b then res := res || 'B';
        else res := res || 'E';
    end case;
    return res;
end;
select f_29017_char_null() as r from db_root;
select (cast('a' as char(2)) between null and cast('a' as char(1))) as b1,
       (cast('a' as char(2)) not between null and cast('a' as char(1))) as b2,
       (null between cast('a' as char(1)) and cast('a' as char(2))) as b3,
       (cast('a' as char(2)) between cast('a' as char(1)) and null) as b4,
       (cast('b' as char(2)) between null and cast('a' as char(1))) as b5 from db_root;
select (cast('a' as char(2)) in (null, cast('a' as char(1)))) as i1,
       (cast('a' as char(2)) not in (null, cast('a' as char(1)))) as i2,
       (cast('b' as char(2)) in (null, cast('a' as char(1)))) as i3,
       case cast('a' as char(2)) when null then 'X' when cast('a' as char(1)) then 'B' else 'E' end as c1 from db_root;

evaluate 'Case 9: with z = DOUBLE -0.0 and y = FLOAT -0.0 - z between 0.0 and 1.0, z not between 0.0 and 1.0,';
evaluate 'Case 9: y between 0.0 and 1.0, y not between 0.0 and 1.0, z between -1.0 and -0.0, z between null and 1.0';
-- z and y become -0.0 by multiplying 0.0 by -1.0, and the literals with e0 or f are DOUBLE or FLOAT, not NUMERIC
create or replace function f_29017_minus_zero() return varchar as
    z double := 0.0e0;
    y float := 0.0f;
    function to_str(x boolean) return varchar as
    begin
        if x is null then
            return 'N';
        elsif x then
            return 'T';
        end if;
        return 'F';
    end;
begin
    z := z * -1.0e0;
    y := y * -1.0f;
    return to_str(z between 0.0e0 and 1.0e0) || to_str(z not between 0.0e0 and 1.0e0)
        || to_str(y between 0.0f and 1.0f) || to_str(y not between 0.0f and 1.0f)
        || to_str(z between -1.0e0 and -0.0e0) || to_str(z between null and 1.0e0);
end;
select f_29017_minus_zero() as r from db_root;
select (cast(0.0e0 as double) * -1.0e0 between 0.0e0 and 1.0e0) as d1,
       (cast(0.0e0 as double) * -1.0e0 not between 0.0e0 and 1.0e0) as d2,
       (cast(0.0e0 as float) * cast(-1.0e0 as float) between cast(0.0e0 as float) and cast(1.0e0 as float)) as f1,
       (cast(0.0e0 as float) * cast(-1.0e0 as float) not between cast(0.0e0 as float) and cast(1.0e0 as float)) as f2,
       (cast(0.0e0 as double) * -1.0e0 between -1.0e0 and -0.0e0) as d3,
       (cast(0.0e0 as double) * -1.0e0 between null and 1.0e0) as d4 from db_root;

drop function f_29017_repro;
drop function f_29017_truth_table;
drop function f_29017_branch;
drop function f_29017_between_short;
drop function f_29017_between_int;
drop function f_29017_between_bigint;
drop function f_29017_between_numeric;
drop function f_29017_between_float;
drop function f_29017_between_double;
drop function f_29017_between_varchar;
drop function f_29017_between_char;
drop function f_29017_between_date;
drop function f_29017_between_time;
drop function f_29017_between_datetime;
drop function f_29017_between_timestamp;
drop function f_29017_between_boolean;
drop function f_29017_between_mixed_num;
drop function f_29017_between_mixed_date;
drop function f_29017_char_null;
drop function f_29017_minus_zero;
