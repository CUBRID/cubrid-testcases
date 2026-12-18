/**
 *  This test case verifies CBRD-28968: ELT () given five or more different argument types that cannot be cast to
 *  VARCHAR wrote past the end of the four-entry list of such types while checking the arguments
 *
 *  The check keeps at most four unsupported types to name in the error message, but once the list was full the loop
 *  went on and wrote the fifth type past the end of the list, on the stack. The count then went past four, so none of
 *  the error cases (one to four types) matched and a later, wrong error came back (for example "Cannot coerce
 *  multiset{1} to type varchar." instead of naming the types). Now the check stops when the list is full and the error
 *  names the first four unsupported types, in the order of the type numbers.
 *
 *  Every case runs the query with EXECUTE IMMEDIATE in f_28968 (), which returns the error message up to its first
 *  period, so the answer compares the message text and not only the error code. Case 7 does the same with host
 *  variables through f_28968_hv (), which binds two values with USING.
 *
 *  Coverage:
 *    Case 1:  five different unsupported types (BIT, BIT VARYING, JSON, SET, MULTISET) name the first four
 *    Case 2:  six and seven different unsupported types (also SEQUENCE; then also BLOB, with VARCHAR and INTEGER
 *             between them) name the first four
 *    Case 3:  the same unsupported type given more than once counts once (five arguments, three types)
 *    Case 4:  four, two and one unsupported types are still named as before
 *    Case 5:  unsupported types from table columns (BIT, BIT VARYING, JSON, SET, MULTISET, LIST, BLOB, CLOB)
 *    Case 6:  ELT () over supported types still runs
 *    Case 7:  the same statements prepared with host variables: through f_28968_hv () the error names the first four,
 *             and a direct PREPARE fails with the same error code (-494), compared by code only
 */

drop table if exists t_28968;

create or replace function f_28968 (q varchar) return varchar as
begin
  execute immediate q;
  return 'ok';
exception
  when others then
    return substr (sqlerrm, 1, instr (sqlerrm, '.'));
end;

create or replace function f_28968_hv (q varchar) return varchar as
begin
  execute immediate q using 3, 'a';
  return 'ok';
exception
  when others then
    return substr (sqlerrm, 1, instr (sqlerrm, '.'));
end;

create table t_28968 (id int, b bit (8), vb bit varying, j json, s set (int), ms multiset (int), l list (int), bl blob,
                      cl clob, v varchar (10));
insert into t_28968 (id, b, vb, j, s, ms, l, v) values (1, B'1', B'1', '{}', {1}, {1}, {1}, 'a');

evaluate 'Case 1: five different unsupported types; the error names the first four';
select f_28968 ('select elt (1, B''1'', cast (B''1'' as bit varying), cast (''{}'' as json), set {1}, multiset {1})') as r;
select f_28968 ('select elt (1, multiset {1}, set {1}, cast (''{}'' as json), cast (B''1'' as bit varying), B''1'')') as r;

evaluate 'Case 2: six and seven different unsupported types; the error names the first four';
select f_28968 ('select elt (1, B''1'', cast (B''1'' as bit varying), cast (''{}'' as json), set {1}, multiset {1}, sequence {1})') as r;
select f_28968 ('select elt (1, sequence {1}, ''a'', multiset {1}, 1, set {1}, cast (''[1]'' as json), cast (B''1'' as bit varying), X''ab'', bl) from t_28968') as r;

evaluate 'Case 3: the same unsupported type more than once counts once';
select f_28968 ('select elt (1, B''1'', X''ab'', set {1}, set {2}, cast (''{}'' as json))') as r;

evaluate 'Case 4: four, two and one unsupported types';
select f_28968 ('select elt (1, B''1'', cast (B''1'' as bit varying), cast (''{}'' as json), set {1})') as r;
select f_28968 ('select elt (1, ''a'', multiset {1}, 2, sequence {1})') as r;
select f_28968 ('select elt (1, ''a'', B''1'')') as r;

evaluate 'Case 5: unsupported types from table columns';
select f_28968 ('select elt (id, b, vb, j, s, ms, l, bl, cl) from t_28968') as r;
select f_28968 ('select elt (id, v, l, ms, s, j) from t_28968') as r;
select f_28968 ('select elt (id, v, bl, cl) from t_28968') as r;

evaluate 'Case 6: supported types still run';
select elt (2, 'a', 1, date '2020-01-02', 1.5, null) as r1, elt (3, 'a', 1, date '2020-01-02') as r2, elt (5, 'a') as r3;
select elt (id, v, 'b') as r from t_28968;

evaluate 'Case 7: prepared with host variables';
prepare st from 'select elt (?, B''1'', cast (B''1'' as bit varying), cast (''{}'' as json), set {1}, multiset {1}, ?)';
select f_28968_hv ('select elt (?, B''1'', cast (B''1'' as bit varying), cast (''{}'' as json), set {1}, multiset {1}, ?)') as r;
select f_28968_hv ('select elt (?, multiset {1}, set {1}, cast (''{}'' as json), cast (B''1'' as bit varying), B''1'', ?)') as r;
select f_28968_hv ('select elt (?, ?, ''b'', 3)') as r;
prepare st from 'select elt (?, ?, ''b'', 3) as r';
execute st using 3, 'a';
deallocate prepare st;

drop table t_28968;
drop function f_28968;
drop function f_28968_hv;
