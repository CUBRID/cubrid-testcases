/**
 *  This test case verifies CBRD-28635: Skip predicate evaluation for the rows before the lower bound of a row number predicate
 *
 *  LIMIT m, n becomes the predicate num > m and num <= m + n, on ORDERBY_NUM after ORDER BY, on INST_NUM without
 *  ORDER BY, and on GROUPBY_NUM after GROUP BY. The executor now reads the lower bound of such a predicate (num > v
 *  or num >= v) once per execution and returns false for the rows up to it without evaluating the predicate, when
 *  every term compares the row number to a number or NULL: a literal, a host variable, or a sum, difference,
 *  product, quotient, or negation of them (the sum that LIMIT m, n builds is one form). Any other term (a session
 *  variable assignment, a column, an expression of the row number, an OR) falls back to evaluating every row, and
 *  a bound that raises an error is not used, so the rows, errors, and side effects stay the same (Cases 13 and 18).
 *
 *  Each case prints the rows at the bounds 0, 1, the row count, and past it, with literals and host variables,
 *  and compares a query to its twin, whose bound sits inside an OR so no lower bound is read.
 *
 *  Coverage:
 *    Case 1:  ORDER BY with LIMIT at the offsets 0, 1, the row count and past it
 *    Case 2:  FOR ORDERBY_NUM with greater than, at least, a fraction, a negative value, a reversed comparison
 *    Case 3:  ORDER BY with LIMIT and its twin, through a sort and through DISTINCT
 *    Case 4:  no ORDER BY - LIMIT and INST_NUM over an index scan, at the same bounds
 *    Case 5:  an ORDER BY that the index scan skips - LIMIT and its twin
 *    Case 6:  GROUP BY with LIMIT and HAVING GROUPBY_NUM at the same bounds, and WITH ROLLUP
 *    Case 7:  a bound that reads an aggregate is evaluated for each group, in two runs
 *    Case 8:  host variables bound to LIMIT and to each row number, with NULL
 *    Case 9:  analytic functions and a hash join with LIMIT and their twins
 *    Case 10: a string bound, as a literal and as a host variable, keeps the evaluation of each row
 *    Case 11: a correlated subquery with LIMIT runs again for each outer row and starts its counter again
 *    Case 12: LIMIT in each branch of UNION ALL counts the rows of its own branch
 *    Case 13: a term that divides by zero or assigns a session variable keeps the evaluation of every row, so the
 *             lower bound is not used and each order of the terms gives the result of the evaluation without it:
 *             with a bound that no row passes, INST_NUM raises the error in both orders, while ORDERBY_NUM and
 *             GROUPBY_NUM raise it in one order and return no rows in the other, and the variable adds up the row
 *             numbers of all rows. INST_NUM with such a term behaves the same in an analytic function, a hash join
 *             and CONNECT BY, which read the lower bound too
 *    Case 14: GROUP BY over an index that the scan reads in group order (skip GROUP BY)
 *    Case 15: BIGINT bounds and bounds out of the BIGINT range
 *    Case 16: a HAVING term that only some groups pass (sum(ca) > 40) next to GROUPBY_NUM () > v - the counter
 *             counts the groups that pass the term, so the bound skips the first of them, not the first groups
 *    Case 17: a FLOAT host variable above 2^24 compares with a row number rounded to FLOAT
 *    Case 18: the forms of the bound the executor reads - LIMIT with host variables, ROWNUM, INST_NUM,
 *             ORDERBY_NUM and GROUPBY_NUM with a range, BETWEEN, a cast, and a sum, a difference, a product,
 *             a quotient or a negation of host variables - and the forms it does not read - an OR, an expression
 *             of the row number, a column - give the rows the predicate selects
 *    Case 19: an ordinary IS NULL or EXISTS term ANDed with a row number bound gives the same rows regardless
 *             of the AND order
 */

drop table if exists ta, tb, tc, td, te;

create table ta (ca int primary key, cb int, cc int);
insert into ta select rownum, mod (rownum * 7, 20), mod (rownum, 5) from db_class x, db_class y limit 20;
create table tb (ca int, cb varchar(10));
insert into tb values (0, 'zero'), (1, 'one'), (2, 'two'), (3, 'three'), (4, 'four');

evaluate 'Case 1: ORDER BY with LIMIT at the offsets 0, 1, the row count and past it';
select ca, cb from ta order by cb, ca limit 0, 3;
select ca, cb from ta order by cb, ca limit 1, 3;
select ca, cb from ta order by cb, ca limit 17, 5;
select ca, cb from ta order by cb, ca limit 20, 3;
select ca, cb from ta order by cb, ca limit 25, 3;

evaluate 'Case 2: FOR ORDERBY_NUM with greater than, at least, a fraction, a negative value, a reversed comparison';
select ca, cb from ta order by cb, ca for orderby_num () > 17;
select ca, cb from ta order by cb, ca for orderby_num () >= 18;
select ca, cb from ta order by cb, ca for orderby_num () > 17.5;
select ca, cb from ta order by cb, ca for orderby_num () >= 17.5 and orderby_num () < 20;
select ca, cb from ta order by cb, ca for orderby_num () > -1 and orderby_num () <= 2;
select ca, cb from ta order by cb, ca for 17 < orderby_num ();
select ca, cb from ta order by cb, ca for 18 <= orderby_num ();
select ca, cb from ta order by cb, ca for orderby_num () between 18 and 19;
select ca, cb from ta order by cb, ca for orderby_num () > 20;

evaluate 'Case 3: ORDER BY with LIMIT and its twin, through a sort and through DISTINCT';
select ca, cb from ta order by cb desc, ca limit 15, 3;
select ca, cb from ta order by cb desc, ca for orderby_num () <= 18 and (orderby_num () > 15 or orderby_num () < 0);

select distinct cc from ta order by cc limit 2, 5;
select distinct cc from ta order by cc for orderby_num () <= 7 and (orderby_num () > 2 or orderby_num () < 0);

evaluate 'Case 4: no ORDER BY - LIMIT and INST_NUM over an index scan, at the same bounds';
select ca from ta where ca > 0 using index pk_ta_ca limit 0, 2;
select ca from ta where ca > 0 using index pk_ta_ca limit 1, 2;
select ca from ta where ca > 0 using index pk_ta_ca limit 18, 5;
select ca from ta where ca > 0 using index pk_ta_ca limit 20, 5;

select ca from ta where ca > 0 and inst_num () > 17 using index pk_ta_ca;
select ca from ta where ca > 0 and inst_num () >= 17.5 using index pk_ta_ca;
select ca from ta where ca > 0 and 18 < rownum using index pk_ta_ca;
select ca from ta where ca > 0 and 19 <= rownum using index pk_ta_ca;
select ca from ta where ca > 0 and (inst_num () > 17 or inst_num () < 0) using index pk_ta_ca;

select count(*) from (select ca from ta limit 15, 10) x;

evaluate 'Case 5: an ORDER BY that the index scan skips - LIMIT and its twin';
--@queryplan
select ca from ta where ca > 0 using index pk_ta_ca order by ca limit 15, 3;

--@queryplan
select ca from ta where ca > 0 using index pk_ta_ca order by ca for orderby_num () <= 18 and (orderby_num () > 15 or orderby_num () < 0);

evaluate 'Case 6: GROUP BY with LIMIT and HAVING GROUPBY_NUM at the same bounds, and WITH ROLLUP';
select cc, count(*), sum(ca) from ta group by cc limit 0, 2;
select cc, count(*), sum(ca) from ta group by cc limit 1, 2;
select cc, count(*), sum(ca) from ta group by cc limit 5, 2;

select cc, count(*), sum(ca) from ta group by cc having groupby_num () > 3;
select cc, count(*), sum(ca) from ta group by cc having groupby_num () >= 3.5;
select cc, count(*), sum(ca) from ta group by cc having 3 < groupby_num ();
select cc, count(*), sum(ca) from ta group by cc having 4 <= groupby_num ();
select cc, count(*), sum(ca) from ta group by cc having groupby_num () > 3 or groupby_num () < 0;
select cc, count(*), sum(ca) from ta group by cc having count(*) > 3 and groupby_num () > 2;

select cc, count(*), sum(ca) from ta group by cc with rollup limit 3, 5;

evaluate 'Case 7: a bound that reads an aggregate is evaluated for each group, in two runs';
prepare q_agg from 'select cc, max(ca) from ta group by cc having groupby_num () > max(ca) - 17';
execute q_agg;
execute q_agg;
deallocate prepare q_agg;

evaluate 'Case 8: host variables bound to LIMIT and to each row number, with NULL';
prepare q_ord from 'select ca, cb from ta order by cb, ca limit ?, ?';
execute q_ord using 17, 5;
execute q_ord using 0, 2;
execute q_ord using 20, 2;
deallocate prepare q_ord;

prepare q_ordnum from 'select ca, cb from ta order by cb, ca for orderby_num () > ?';
execute q_ordnum using 18;
execute q_ordnum using 3;
execute q_ordnum using null;
deallocate prepare q_ordnum;

prepare q_inst from 'select ca from ta where ca > 0 and inst_num () > ? using index pk_ta_ca';
execute q_inst using 18;
execute q_inst using 3;
execute q_inst using 18.5;
execute q_inst using null;
deallocate prepare q_inst;

prepare q_grp from 'select cc, count(*) from ta group by cc having groupby_num () > ?';
execute q_grp using 3;
execute q_grp using 1;
execute q_grp using null;
deallocate prepare q_grp;

prepare q_ge from 'select ca from ta where ca > 0 and inst_num () >= ? using index pk_ta_ca';
execute q_ge using 19;
execute q_ge using 2;
execute q_ge using 18.4;
deallocate prepare q_ge;

evaluate 'Case 9: analytic functions and a hash join with LIMIT and their twins';
select ca, cb, sum(cb) over () s, row_number () over (order by cb, ca) r from ta order by r limit 15, 3;
select ca, count(*) over () c from ta where ca > 0 and inst_num () > 17 using index pk_ta_ca;
select ca, count(*) over () c from ta where ca > 0 and (inst_num () > 17 or inst_num () < 0) using index pk_ta_ca;

-- the rows of a hash join come in no fixed order, so these cases print only how many rows each offset leaves
--@queryplan
select /*+ use_hash */ count(*) from ta r, tb p where r.cc = p.ca;
select count(*) from (select /*+ use_hash */ r.ca from ta r, tb p where r.cc = p.ca limit 15, 10) x;
select count(*) from (select /*+ use_hash */ r.ca from ta r, tb p where r.cc = p.ca and (inst_num () > 15 or inst_num () < 0)) x;
select count(*) from (select /*+ use_hash */ r.ca from ta r, tb p where r.cc = p.ca limit 19, 10) x;
select count(*) from (select /*+ use_hash */ r.ca from ta r, tb p where r.cc = p.ca limit 20, 10) x;

evaluate 'Case 10: a string bound, as a literal and as a host variable, keeps the evaluation of each row';
select ca, cb from ta order by cb, ca for orderby_num () > '17';
select ca from ta where ca > 0 and inst_num () > '18' using index pk_ta_ca;
select cc, count(*) from ta group by cc having groupby_num () > '3';

prepare q_str from 'select ca, cb from ta order by cb, ca limit ?, ?';
execute q_str using '17', '5';
deallocate prepare q_str;

evaluate 'Case 11: a correlated subquery with LIMIT runs again for each outer row and starts its counter again';
select p.ca, (select count(*) from (select r.ca from ta r where r.cc = p.ca order by r.ca limit 2, 5) x) c from tb p order by p.ca;
select p.ca, (select max(r.ca) from ta r where r.ca > 0 and r.cc = p.ca and inst_num () > 3 using index pk_ta_ca) m from tb p order by p.ca;

evaluate 'Case 12: LIMIT in each branch of UNION ALL counts the rows of its own branch';
select ca from ((select ca from ta order by ca limit 18, 5) union all (select ca from ta order by ca desc limit 18, 5)) u order by ca;
select cc from ((select cc from ta group by cc limit 3, 5) union all (select cc from ta group by cc limit 4, 5)) u order by cc;

evaluate 'Case 13: a term that raises an error or has a side effect keeps the evaluation of every row';
select ca, cb from ta order by cb, ca for orderby_num () > 25 and orderby_num () / 0 > 1;
select ca, cb from ta order by cb, ca for orderby_num () / 0 > 1 and orderby_num () > 25;
select ca, cb from ta order by cb, ca for orderby_num () > 15 and orderby_num () / 0 > 1;
select ca from ta where ca > 0 and inst_num () > 25 and inst_num () / 0 > 1 using index pk_ta_ca;
select ca from ta where ca > 0 and inst_num () / 0 > 1 and inst_num () > 25 using index pk_ta_ca;
select ca from ta where ca > 0 and inst_num () > 15 and inst_num () / 0 > 1 using index pk_ta_ca;
select cc, count(*) from ta group by cc having groupby_num () > 7 and groupby_num () / 0 > 1;
select cc, count(*) from ta group by cc having groupby_num () / 0 > 1 and groupby_num () > 7;
select cc, count(*) from ta group by cc having groupby_num () > 3 and groupby_num () / 0 > 1;

-- at least: n >= 26 has the same bound as n > 25
select ca, cb from ta order by cb, ca for orderby_num () >= 26 and orderby_num () / 0 > 1;
select ca from ta where ca > 0 and inst_num () >= 26 and inst_num () / 0 > 1 using index pk_ta_ca;
select cc, count(*) from ta group by cc having groupby_num () >= 8 and groupby_num () / 0 > 1;

-- an upper bound turns on the top-N sort, and a host variable bound is read at each execution
select ca, cb from ta order by cb, ca for orderby_num () > 25 and orderby_num () <= 30 and orderby_num () / 0 > 1;
prepare q_div from 'select ca from ta where ca > 0 and inst_num () / 0 > 1 and inst_num () > ? using index pk_ta_ca';
execute q_div using 25;
deallocate prepare q_div;

-- a term with a side effect is evaluated for every row: the variable adds up the row numbers of all 20 rows
set @c = cast (0 as bigint);
select ca, cb from ta order by cb, ca for orderby_num () > 18 and (@c := @c + orderby_num ()) > 0;
select @c;

-- the callers other than the scan loop read the lower bound too: an analytic function, a hash join and CONNECT BY
select ca, sum (cb) over () s from ta where ca > 0 and inst_num () / 0 > 1 and inst_num () > 25 using index pk_ta_ca;

--@queryplan
select /*+ use_hash */ r.ca from ta r, tb p where r.cc = p.ca and inst_num () / 0 > 1 and inst_num () > 40;

create table td (id int primary key, pid int);
insert into td select rownum, case when rownum <= 3 then null else (rownum - 1) / 3 end from db_class x, db_class y limit 30;
select id from td where inst_num () / 0 > 1 and inst_num () > 40 start with pid is null connect by prior id = pid;
drop table td;

evaluate 'Case 14: GROUP BY over an index that the scan reads in group order (skip GROUP BY)';
create table tc (ca int, cb int);
insert into tc select mod (rownum, 8), rownum from db_class x, db_class y limit 40;
create index i_tc_ca_cb on tc (ca, cb);

--@queryplan
select ca, count(*) from tc where ca >= 0 group by ca having groupby_num () > 5;
select ca, count(*) from tc where ca >= 0 group by ca having groupby_num () > 5 or groupby_num () < 0;
select ca, count(*) from tc where ca >= 0 group by ca limit 3, 2;
select ca, count(*) from tc where ca >= 0 group by ca having groupby_num () / 0 > 1 and groupby_num () > 9;
drop table tc;

evaluate 'Case 15: BIGINT bounds and bounds out of the BIGINT range';
select count(*) from ta where ca > 0 and inst_num () >= -9223372036854775808 using index pk_ta_ca;
select count(*) from ta where ca > 0 and inst_num () > 9223372036854775807 using index pk_ta_ca;
select count(*) from ta where ca > 0 and inst_num () > 99999999999999999999 using index pk_ta_ca;
select count(*) from ta where ca > 0 and inst_num () > -99999999999999999999 using index pk_ta_ca;

evaluate 'Case 16: a HAVING term that only some groups pass - GROUPBY_NUM counts the groups that pass it';
select cc, count(*), sum(ca) from ta group by cc having sum(ca) > 40 and groupby_num () > 1;
select cc, count(*), sum(ca) from ta group by cc having groupby_num () > 1 and sum(ca) > 40;
select cc, count(*), sum(ca) from ta group by cc having sum(ca) > 40 and groupby_num () >= 2;
select cc, count(*), sum(ca) from ta group by cc having sum(ca) > 40 and (groupby_num () > 1 or groupby_num () < 0);

prepare q_part from 'select cc, count(*), sum(ca) from ta group by cc having sum(ca) > 40 and groupby_num () > ?';
execute q_part using 1;
execute q_part using 2;
execute q_part using 3;
deallocate prepare q_part;

evaluate 'Case 17: a FLOAT host variable above 2^24 compares with a row number rounded to FLOAT (16777219 is 16777220.0)';
-- 4,100 x 4,100 = 16,810,000 rows: the row numbers pass 2^24 (16,777,216), where a FLOAT stops holding every integer
-- a cross join of a 4,100-row table costs less than loading that many rows directly
create table te (ca int);
insert into te select rownum from db_class x, db_class y limit 4100;

prepare q_big_ge from 'select count(*) from te x, te y where inst_num () >= ?';
prepare q_big_gt from 'select count(*) from te x, te y where inst_num () > ?';

set @f_ge = cast (16777220 as float);
set @d_ge = cast (16777220 as double);
set @f_gt = cast (16777220 as float);

execute q_big_ge using @f_ge;
execute q_big_ge using @d_ge;
execute q_big_gt using @f_gt;

deallocate prepare q_big_ge;
deallocate prepare q_big_gt;
drop table te;

evaluate 'Case 18: the forms of the bound the executor reads, and the forms it does not read';
-- LIMIT with a literal offset, with host variables and with the OFFSET keyword
select ca, cb from ta order by cb, ca limit 3 offset 5;

prepare q_lim from 'select ca, cb from ta order by cb, ca limit ?, ?';
execute q_lim using 5, 3;
execute q_lim using null, 3;
execute q_lim using 9223372036854775807, 10;
execute q_lim using 5.5, 3;
deallocate prepare q_lim;

prepare q_lim_n from 'select ca, cb from ta order by cb, ca limit ?, 3';
execute q_lim_n using 5;
deallocate prepare q_lim_n;

prepare q_lim_m from 'select ca, cb from ta order by cb, ca limit 5, ?';
execute q_lim_m using 3;
deallocate prepare q_lim_m;

prepare q_lim_off from 'select ca, cb from ta order by cb, ca limit 3 offset ?';
execute q_lim_off using 5;
deallocate prepare q_lim_off;

prepare q_lim_inst from 'select ca from ta where ca > 0 using index pk_ta_ca limit ?, ?';
execute q_lim_inst using 5, 3;
deallocate prepare q_lim_inst;

prepare q_lim_grp from 'select cc, count(*) from ta group by cc limit ?, ?';
execute q_lim_grp using 2, 2;
deallocate prepare q_lim_grp;

-- a range, BETWEEN and a sum of host variables on each row number
-- (the rows of a scan without ORDER BY come in heap order, so the first two print how many rows the range leaves)
select count(*) from ta where rownum > 5 and rownum <= 8;
select count(*) from ta where rownum between 6 and 8;
select ca, cb from ta order by cb, ca for orderby_num () > 5 and orderby_num () <= 8;
select ca, cb from ta order by cb, ca for orderby_num () between 6 and 8;
select cc, count(*) from ta group by cc having groupby_num () > 1 and groupby_num () <= 3;
select cc, count(*) from ta group by cc having groupby_num () between 2 and 3;

prepare q_sum from 'select ca, cb from ta order by cb, ca for orderby_num () > ? and orderby_num () <= ? + 3';
execute q_sum using 5, 5;
deallocate prepare q_sum;

-- a cast of a literal around the bound
select ca, cb from ta order by cb, ca for orderby_num () > cast (5.5 as float);
select ca, cb from ta order by cb, ca for orderby_num () > cast ('5' as int);
select cc, count(*) from ta group by cc having groupby_num () > cast (1.5 as double);

-- a product, a difference, a quotient and a negation of host variables (11 / 2 is 5, 11.0 / 2 is 5.5)
prepare q_page from 'select ca, cb from ta order by cb, ca limit ? * 3, 3';
execute q_page using 2;
deallocate prepare q_page;

prepare q_page_sub from 'select ca, cb from ta order by cb, ca limit (? - 1) * 3, 3';
execute q_page_sub using 3;
deallocate prepare q_page_sub;

prepare q_mul from 'select ca, cb from ta order by cb, ca for orderby_num () > ? * 5 and orderby_num () <= ? - 1';
execute q_mul using 1, 9;
deallocate prepare q_mul;

prepare q_div_gt from 'select ca, cb from ta order by cb, ca for orderby_num () > ? / 2';
execute q_div_gt using 11;
execute q_div_gt using 11.0;
deallocate prepare q_div_gt;

prepare q_div_ge from 'select ca, cb from ta order by cb, ca for orderby_num () >= ? / 2';
execute q_div_ge using 11;
execute q_div_ge using 11.0;
deallocate prepare q_div_ge;

prepare q_neg from 'select ca, cb from ta order by cb, ca for orderby_num () > - ?';
execute q_neg using -5;
deallocate prepare q_neg;

prepare q_grp_sub from 'select cc, count(*) from ta group by cc having groupby_num () > ? - 1';
execute q_grp_sub using 2;
deallocate prepare q_grp_sub;

-- an expression that raises an error gives no bound, and the rows raise the error as without one
prepare q_ovf from 'select ca, cb from ta order by cb, ca for orderby_num () > ? * ?';
execute q_ovf using 9223372036854775807, 2;
deallocate prepare q_ovf;

prepare q_zero from 'select ca, cb from ta order by cb, ca for orderby_num () > ? / ?';
execute q_zero using 1, 0;
deallocate prepare q_zero;

-- the forms it does not read: an expression of the row number, a column (the NOT becomes > 5 and the <> compares with a number, so those two read the bound)
select ca, cb from ta order by cb, ca for not (orderby_num () <= 5) and orderby_num () <= 8;
select ca, cb from ta order by cb, ca for orderby_num () > 5 and orderby_num () <> 7;
select ca, cb from ta order by cb, ca for orderby_num () > 5 and orderby_num () * 1 <= 8;
select ca, cb from ta order by cb, ca for orderby_num () > 5 and ca > 3;

evaluate 'Case 19: an ordinary IS NULL or EXISTS term ANDed with a row number bound gives the same rows regardless of the AND order';
insert into ta values (21, null, 99);

select ca, cb from ta where cb is null and inst_num () > 5 using index pk_ta_ca;
select ca, cb from ta where inst_num () > 5 and cb is null using index pk_ta_ca;
select ca, cb from ta order by ca for orderby_num () > 5 and cb is null;
select ca, cb from ta order by ca for cb is null and orderby_num () > 5;

select ca from ta t where inst_num () > 5 and exists (select 1 from ta s where s.ca = t.ca) using index pk_ta_ca;

drop table ta, tb;
drop variable @c, @d_ge, @f_ge, @f_gt;
