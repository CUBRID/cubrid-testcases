/**
 *  This test case verifies CBRD-28814: converting a string to NUMERIC drops the integer part when the first 253
 *  fractional digits are all zero
 *
 *  A string to NUMERIC conversion keeps 253 fractional digits. When there were more and none of the kept digits
 *  was significant, the value became zero even with an integer part. A string that starts with a decimal point
 *  and has only zero digits gave a garbage value or a negative zero, and a negative value that rounds to zero at
 *  scale 252 gave a negative zero. Each case prints the converted string next to a twin that must give the same
 *  value, the string without the dropped digits, the string with a leading zero, or a number literal.
 *
 *  Coverage:
 *    Case 1:  a string with an integer part and 254 or more fractional digits whose first 253 are zero keeps
 *             its integer part and sign, like the string without the digits after the 253rd
 *    Case 2:  the same strings through INSERT into a NUMERIC column and an index lookup with the string
 *    Case 3:  a string that starts with a decimal point and has only zero digits is zero, like the string
 *             with a leading zero and the number literal
 *    Case 4:  a negative string that rounds to zero at scale 252 is zero without a sign, and one that does not
 *             round to zero keeps its sign
 *    Case 5:  zeros from negative strings and from positive strings fall into one group
 *    Case 6:  an integer part too large for NUMERIC raises an overflow error instead of turning zero
 */

drop table if exists t_str, t_num, t_grp;

create table t_str (id int primary key, s varchar(1000), twin varchar(1000));
-- twin is s without the fractional digits after the 253rd
insert into t_str values (1, concat('5.', repeat('0', 253), '1'), concat('5.', repeat('0', 253)));
insert into t_str values (2, concat('-5.', repeat('0', 253), '1'), concat('-5.', repeat('0', 253)));
insert into t_str values (3, concat('5.', repeat('0', 254)), concat('5.', repeat('0', 253)));
insert into t_str values (4, concat('123.', repeat('0', 300), '9'), concat('123.', repeat('0', 253)));
insert into t_str values (5, concat('-0.', repeat('0', 253), '1'), concat('-0.', repeat('0', 253)));
insert into t_str values (6, concat('5.', repeat('0', 252), '1'), concat('5.', repeat('0', 252), '1'));

evaluate 'Case 1: a string with 254 or more fractional digits whose first 253 are zero keeps its integer part';
select id, cast(s as numeric(38,10)) as n, cast(twin as numeric(38,10)) as n_twin from t_str order by id;
select id, cast(cast(s as numeric) as numeric(38,10)) as n, cast(cast(twin as numeric) as numeric(38,10)) as n_twin from t_str order by id;

evaluate 'Case 2: the same strings through INSERT into a NUMERIC column and an index lookup';
create table t_num (id int primary key, n numeric(38,10));
create index i_num_n on t_num (n);
insert into t_num select id, s from t_str;
select id, n from t_num order by id;
select id, n from t_num where n = concat('5.', repeat('0', 253), '1') order by id;
select id, n from t_num where n = concat('-5.', repeat('0', 253), '1') order by id;

evaluate 'Case 3: a string that starts with a decimal point and has only zero digits is zero';
select cast('.000' as numeric) as s, cast('0.000' as numeric) as s_lead, .000 as lit;
select cast('-.000' as numeric) as s, cast('-0.000' as numeric) as s_lead, -.000 as lit;
select cast('+.000' as numeric) as s, cast('+0.000' as numeric) as s_lead;
-- 41 or more zero digits after the decimal point
select cast(concat('.', repeat('0', 41)) as numeric) as s, cast(concat('0.', repeat('0', 41)) as numeric) as s_lead, .00000000000000000000000000000000000000000 as lit;
select cast(concat('.', repeat('0', 100)) as numeric) = 0 as s_is_zero, length(cast(cast(concat('.', repeat('0', 100)) as numeric) as varchar(300))) as s_len, length(cast(cast(concat('0.', repeat('0', 100)) as numeric) as varchar(300))) as s_lead_len;
select cast(concat('-.', repeat('0', 100)) as numeric) = 0 as s_is_zero, length(cast(cast(concat('-.', repeat('0', 100)) as numeric) as varchar(300))) as s_len, length(cast(cast(concat('-0.', repeat('0', 100)) as numeric) as varchar(300))) as s_lead_len;
select cast(concat('.', repeat('0', 300)) as numeric(38,10)) as s, cast(concat('-.', repeat('0', 300)) as numeric(38,10)) as s_neg;

evaluate 'Case 4: a negative string that rounds to zero at scale 252 is zero without a sign';
-- the 253rd fractional digit is the only significant digit, and scale 252 drops it
select left(cast(cast(concat('-.', repeat('0', 252), '4') as numeric) as varchar(300)), 6) as s_head, length(cast(cast(concat('-.', repeat('0', 252), '4') as numeric) as varchar(300))) as s_len;
select left(cast(cast(concat('-0.', repeat('0', 252), '4') as numeric) as varchar(300)), 6) as s_head, length(cast(cast(concat('-0.', repeat('0', 252), '4') as numeric) as varchar(300))) as s_len;
-- a 253rd digit of 6 rounds up to the 252nd, so the value is not zero and keeps its sign
select left(cast(cast(concat('-.', repeat('0', 252), '6') as numeric) as varchar(300)), 6) as s_head, right(cast(cast(concat('-.', repeat('0', 252), '6') as numeric) as varchar(300)), 3) as s_tail, length(cast(cast(concat('-.', repeat('0', 252), '6') as numeric) as varchar(300))) as s_len;
select cast('-.5' as numeric) as s, cast('-0.5' as numeric) as s_lead, -.5 as lit;

evaluate 'Case 5: zeros from negative strings and from positive strings fall into one group';
create table t_grp (id int primary key, n numeric);
insert into t_grp values (1, '0.000');
insert into t_grp values (2, '.000');
insert into t_grp values (3, '-.000');
insert into t_grp values (4, '-0.000');
insert into t_grp values (5, '1.000');
select n, count(*) from t_grp group by n order by n;
select id, n from t_grp where n = 0 order by id;

evaluate 'Case 6: an integer part too large for NUMERIC raises an overflow error instead of turning zero';
-- fails on purpose with the overflow error of NUMERIC, as the 254-digit integer alone does
select cast(concat(repeat('9', 254), '.', repeat('0', 253), '1') as numeric);

drop table t_str, t_num, t_grp;
