/**
 *  This test case verifies CBRD-28853: the PL server finds the main class of a PL/CSQL routine
 *  without taking the class loader lock.
 *
 *  The PL server keeps, for each session, the main classes of the routines that the session
 *  has called, and returns a kept class only when the class name asked for is the same.
 *  CREATE OR REPLACE, and DROP followed by CREATE, give the routine a main class of a new name.
 *  Each case calls a routine on two connections, changes it on one of them, and calls it again
 *  on the other one, which still keeps the class of the old body. That call must run the new
 *  body. The calls on the connection that made the change are checked by other TCs.
 *
 *  Coverage:
 *    Case 1:  a function replaced on another connection runs its new body
 *    Case 2:  a procedure replaced on another connection runs its new body
 *    Case 3:  a function dropped and created again on another connection runs its new body
 *    Case 4:  a function whose nested function changes on another connection runs the new
 *             nested function, which its main class finds through the class loader of the routine
 */

-- c1 and c2 are two connections, so two sessions of the PL server
@c1: autocommit on;
@c2: autocommit on;

@c1: drop table if exists t_arg, t_log;
@c1: create table t_arg (a int);
@c1: insert into t_arg values (1), (2), (3);
@c1: create table t_log (k int, tag varchar(8));
@c1: create or replace function f_ver(n int) return int as begin return n + 100; end;
@c1: create or replace procedure p_ver(n int) as begin insert into t_log values (n, 'p1'); end;
@c1: create or replace function f_nest(n int) return int as function g_add(m int) return int is begin return m + 500; end; begin return g_add(n) * 10; end;


evaluate 'Case 1: a function replaced on another connection runs its new body';
@c1: select a, f_ver(a) from t_arg order by a;
@c2: select a, f_ver(a) from t_arg order by a;
@c2: create or replace function f_ver(n int) return int as begin return n + 200; end;
@c1: select a, f_ver(a) from t_arg order by a;
@c2: select a, f_ver(a) from t_arg order by a;
-- the other way round: c1 changes the body that c2 has called
@c1: create or replace function f_ver(n int) return int as begin return n + 300; end;
@c2: select a, f_ver(a) from t_arg order by a;
@c1: select a, f_ver(a) from t_arg order by a;


evaluate 'Case 2: a procedure replaced on another connection runs its new body';
@c1: call p_ver(1);
@c2: call p_ver(2);
@c2: create or replace procedure p_ver(n int) as begin insert into t_log values (n, 'p2'); end;
@c1: call p_ver(3);
@c2: call p_ver(4);
@c1: select k, tag from t_log order by k;


evaluate 'Case 3: a function dropped and created again on another connection runs its new body';
@c2: drop function f_ver;
@c2: create function f_ver(n int) return int as begin return n + 400; end;
@c1: select a, f_ver(a) from t_arg order by a;
@c2: select a, f_ver(a) from t_arg order by a;


evaluate 'Case 4: a function whose nested function changes on another connection runs the new nested function';
-- only the nested function g_add changes: the body of f_nest stays the same
@c1: select a, f_nest(a) from t_arg order by a;
@c2: select a, f_nest(a) from t_arg order by a;
@c2: create or replace function f_nest(n int) return int as function g_add(m int) return int is begin return m + 600; end; begin return g_add(n) * 10; end;
@c1: select a, f_nest(a) from t_arg order by a;
@c2: select a, f_nest(a) from t_arg order by a;


@c1: drop function f_ver;
@c1: drop function f_nest;
@c1: drop procedure p_ver;
@c1: drop table t_arg, t_log;
