/**
 *  This test case verifies CBRD-28027: an OR of conditions that hold an AND inside IS TRUE, IS NOT FALSE, CASE or IF
 *  keeps every branch, even when the branches share the first conjunct of that AND
 *
 *  The CNF conversion of a search condition walked under its atoms - IS [NOT] TRUE/FALSE, CASE, IF, a comparison -
 *  and turned an AND among their operands into a CNF list. Such an operand printed as its first conjunct only, and the
 *  common factor search of an OR compares printed forms: ((a > 0 and a = 1) is true) or ((a > 0 and a = 2) is true)
 *  took the two branches for one and lost the rows of the other. The conversion now goes into AND and OR only.
 *
 *  Coverage:
 *    Case 1: IS TRUE, IS NOT FALSE, a CASE WHEN condition and an IF condition whose AND share the first conjunct, and
 *            the IS TRUE form with another conjunct in each branch (the reported forms)
 *    Case 2: forms that were right - the first conjunct differs, an OR inside, a plain AND, the same expression in the
 *            SELECT list
 *    Case 3: the same OR in HAVING, in the ON of a LEFT OUTER JOIN, in START WITH, and in the WHERE of a DELETE
 *    Case 4: an AND of three conjuncts, and a real common factor outside the atoms, which is still taken out
 *    Case 5: a guard inside an atom keeps guarding - (a = 1 and 10 / b > 1) or (a = 3 and b = 0) under IS TRUE in
 *            HAVING and START WITH, which were distributed so that 10 / b ran on b = 0 (division by zero) - and the
 *            OR of atoms in XOR and in the WHERE of a MERGE
 *    Case 6: the IS NOT TRUE and IS FALSE forms of the reported OR
 *    Case 7: an AND under IS TRUE whose conjuncts are in parentheses, against a branch that is its first conjunct
 *            only, and the same condition without the parentheses
 *    Case 8: an AND in a CASE WHEN condition that the OR copies when it splits its branches, which kept the first
 *            conjunct only and took the THEN branch, and the same condition under IS TRUE
 *    Case 9: an AND under NOT in a branch of an OR whose other branch is the NOT of its first conjunct, and the
 *            control with that branch written as a not equal
 *    Case 10: an equality that substitutes a column inside an AND under IS NOT FALSE or IS TRUE, with no OR and
 *             no common factor, and the controls with the AND in the other order or with an IN
 *    Case 11: an OR of a contradiction and its NOT under IS TRUE, IS FALSE and CASE, where the NOT of an AND took
 *             the place of the other branch, the shortest form, and the controls in a plain WHERE and in the other
 *             order of the branches
 */

drop table if exists t_28027, u_28027, d_28027, m_28027, p_28027, c_28027, n_28027, s_28027, x_28027;

create table t_28027 (a int, b int);
insert into t_28027 values (1, 1), (2, 1), (3, 0);
create table u_28027 (a int);
insert into u_28027 values (1), (2);
create table d_28027 (a int);
insert into d_28027 values (1), (2), (3);
create table m_28027 (a int);
insert into m_28027 values (1), (2);

evaluate 'Case 1: the reported forms; result = 2, 2, 2, 2, 2';
select count (*) as is_true from t_28027 where ((a > 0 and a = 1) is true) or ((a > 0 and a = 2) is true);
select count (*) as is_not_false from t_28027 where ((a > 0 and a = 1) is not false) or ((a > 0 and a = 2) is not false);
select count (*) as case_when from t_28027
  where (case when a > 0 and a = 1 then 1 else 0 end) = 1 or (case when a > 0 and a = 2 then 1 else 0 end) = 1;
select count (*) as if_cond from t_28027 where if (a > 0 and a = 1, 1, 0) = 1 or if (a > 0 and a = 2, 1, 0) = 1;
select count (*) as with_conjunct from t_28027
  where (a = 1 and ((a > 0 and a = 1) is true)) or (a = 2 and ((a > 0 and a = 2) is true));

evaluate 'Case 2: forms that were right; result = 2, 2, 2, 2';
select count (*) as first_differs from t_28027 where ((a = 1 and a > 0) is true) or ((a = 2 and a > 0) is true);
select count (*) as or_inside from t_28027 where ((a > 5 or a = 1) is true) or ((a > 5 or a = 2) is true);
select count (*) as plain_and from t_28027 where (a > 0 and a = 1) or (a > 0 and a = 2);
select sum (case when ((a > 0 and a = 1) is true) or ((a > 0 and a = 2) is true) then 1 else 0 end) as select_list
  from t_28027;

evaluate 'Case 3: other clauses; HAVING 1, 2 / ON (1, 1), (2, 2) / START WITH 1, 2 / DELETE leaves 3';
select a from t_28027 group by a having ((a > 0 and a = 1) is true) or ((a > 0 and a = 2) is true) order by 1;
select u.a, t.a from u_28027 u left outer join t_28027 t
  on u.a = t.a and (((t.a > 0 and t.a = 1) is true) or ((t.a > 0 and t.a = 2) is true)) order by 1;
select a from t_28027 start with ((a > 0 and a = 1) is true) or ((a > 0 and a = 2) is true)
  connect by prior a = a - 10 order by 1;
delete from d_28027 where ((a > 0 and a = 1) is true) or ((a > 0 and a = 2) is true);
select a from d_28027 order by 1;

evaluate 'Case 4: three conjuncts, and a common factor outside the atoms; result = 2, 2';
select count (*) as three_conjuncts from t_28027
  where ((a > 0 and a < 9 and a = 1) is true) or ((a > 0 and a < 9 and a = 2) is true);
select count (*) as common_outside from t_28027
  where (((a > 0 and a = 1) is true) and b = 1) or (((a > 0 and a = 2) is true) and b = 1);

evaluate 'Case 5: a guard inside an atom, XOR, MERGE; HAVING (1, 1), (3, 0) / START WITH 1, 3 / XOR 2 / MERGE 11, 12';
select a, b from t_28027 group by a, b
  having (((a = 1 and 10 / b > 1) or (a = 3 and b = 0)) is true) order by 1;
select a from t_28027
  start with (((a = 1 and 10 / b > 1) or (a = 3 and b = 0)) is true) connect by prior a = a - 10 order by 1;
select count (*) as xor_atom from t_28027
  where ((a > 0 and a = 1) xor false) or ((a > 0 and a = 2) xor false);
merge into m_28027 m using t_28027 t on (m.a = t.a)
  when matched then update set m.a = m.a + 10
  where ((t.a > 0 and t.a = 1) is true) or ((t.a > 0 and t.a = 2) is true);
select a from m_28027 order by 1;

evaluate 'Case 6: IS NOT TRUE and IS FALSE; result = 3, 3';
select count (*) as is_not_true from t_28027 where ((a > 0 and a = 1) is not true) or ((a > 0 and a = 2) is not true);
select count (*) as is_false from t_28027 where ((a > 0 and a = 1) is false) or ((a > 0 and a = 2) is false);

create table p_28027 (a int);
insert into p_28027 values (1), (2), (5);

evaluate 'Case 7: conjuncts in parentheses, then without them; result = 3, 3';
select count (*) as parenthesized from p_28027 where (((a > 0) and (a = 5)) is true) or ((a > 0) is true);
select count (*) as plain from p_28027 where ((a > 0 and a = 5) is true) or ((a > 0) is true);

create table c_28027 (c0 bigint, c1 varchar);
insert into c_28027 values (1, null), (9, '1'), (2, '5');

evaluate 'Case 8: an AND in a CASE WHEN condition that the OR copies, then under IS TRUE; result = 1, 1';
select count (*) as case_copied from c_28027
  where (c1 is null and c1 is null and c1 is null)
     or ((c1 is null and c1 is null)
         or ((c1 is null and c1 is null and c1 is null)
             or not (((c1 is not null or c1 is null) or c1 is null)
                     and ((c1 > c1)
                          or ((case when ((((c1 <=> c1) or (c1 in (c0, (+ c0))))
                                           and not ((c1 <=> c1) or (c1 in (c0, (+ c0)))))
                                          and (((c1 <=> c1) or (c1 in (c0, (+ c0)))) is not null))
                                    then ltrim (abs (c0)) else c1 end) <= c1)))));
select count (*) as case_is_true from c_28027
  where ((c1 is null and c1 is null and c1 is null)
         or ((c1 is null and c1 is null)
             or ((c1 is null and c1 is null and c1 is null)
                 or not (((c1 is not null or c1 is null) or c1 is null)
                         and ((c1 > c1)
                              or ((case when ((((c1 <=> c1) or (c1 in (c0, (+ c0))))
                                               and not ((c1 <=> c1) or (c1 in (c0, (+ c0)))))
                                              and (((c1 <=> c1) or (c1 in (c0, (+ c0)))) is not null))
                                        then ltrim (abs (c0)) else c1 end) <= c1)))))) is true;

create table n_28027 (c0 double, c1 bigint);
insert into n_28027 values (1.0e0, null), (2.0e0, null), (3.0e0, 7);

evaluate 'Case 9: an AND under NOT, then the control with a not equal; result = 0, 0';
select count (*) as not_and from n_28027 where ((not (c1 = c0)) or (not ((c1 = c0) and (0.5 = c0)))) is null;
select count (*) as not_equal from n_28027 where ((c1 <> c0) or (not ((c1 = c0) and (0.5 = c0)))) is null;

create table s_28027 (d double, c varchar);
insert into s_28027 values (null, ''), (1.0e0, ''), (2.0e0, 'x');

evaluate 'Case 10: an equality that substitutes into an AND under IS NOT FALSE and IS TRUE, then the controls; result = 1, 1, 1, 1';
select count (*) as is_not_false from s_28027 where (((c >= c) and (d <=> null)) is not false) and (c = '');
select count (*) as is_true from s_28027 where (((c >= c) and (d <=> null)) is true) and (c = '');
select count (*) as other_order from s_28027 where (((d <=> null) and (c >= c)) is not false) and (c = '');
select count (*) as in_list from s_28027 where (((c >= c) and (d <=> null)) is not false) and (c in ('', 'zz'));

create table x_28027 (x int);
insert into x_28027 values (1), (2);

evaluate 'Case 11: the NOT of an AND against the NOT of its first conjunct; result = 2, 0, 2, 2, then 2, 2';
select count (*) as is_true from x_28027
  where ((((x > 1) and not (x > 1)) or not ((x > 1) and not (x > 1))) is true);
select count (*) as is_false from x_28027
  where ((((x > 1) and not (x > 1)) or not ((x > 1) and not (x > 1))) is false);
select count (*) as case_when from x_28027
  where 1 = (case when ((x > 1) and not (x > 1)) or not ((x > 1) and not (x > 1)) then 1 else 0 end);
select count (*) as shortest from x_28027
  where (((not (x > 1) and (x > 5)) or not ((x > 1) and (x > 7))) is true);
select count (*) as plain_where from x_28027
  where (((x > 1) and not (x > 1)) or not ((x > 1) and not (x > 1)));
select count (*) as other_order from x_28027
  where ((not ((x > 1) and not (x > 1)) or ((x > 1) and not (x > 1))) is true);

drop table t_28027, u_28027, d_28027, m_28027, p_28027, c_28027, n_28027, s_28027, x_28027;
