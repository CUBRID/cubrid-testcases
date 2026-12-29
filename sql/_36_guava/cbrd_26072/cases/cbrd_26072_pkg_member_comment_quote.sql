/**
 *  This test case verifies CBRD-26072: a quote doubled in the COMMENT of a routine in a package or of its parameter.
 *
 *  COMMENT 'it''s' is stored as it's for a standalone routine and its parameters. For a routine in a package and its
 *  parameters it was stored as it''s, as the PL/CSQL compiler peeled only the enclosing quotes. The COMMENT of a
 *  package itself was stored as it's.
 *
 *  Coverage:
 *    Case 1:  a standalone procedure and its parameter: it's, arg's
 *    Case 2:  a procedure and a function in a package, and the IN and OUT parameters of the procedure: it's, fn's,
 *             arg's, out's
 *    Case 3:  the package itself: pkg's
 */

evaluate 'Case 1: a standalone procedure and its parameter: it''s, arg''s';
create or replace procedure p_q(a int comment 'arg''s') as begin null; end comment 'it''s';
select sp_name, comment from db_stored_procedure where sp_name = 'p_q' and pkg_name is null;
select arg_name, comment from db_stored_procedure_args where sp_name = 'p_q' and pkg_name is null order by index_of;

evaluate 'Case 2: a procedure and a function in a package, and the IN and OUT parameters of the procedure: it''s, fn''s, arg''s, out''s';
create or replace package pk_q as
    procedure p_q(a int comment 'arg''s', b out int comment 'out''s') comment 'it''s';
    function f_q return int comment 'fn''s';
end pk_q comment 'pkg''s';
create or replace package body pk_q as
    procedure p_q(a int, b out int) as begin b := a; end;
    function f_q return int as begin return 1; end;
end pk_q;
select sp_name, comment from db_stored_procedure where pkg_name = 'pk_q' order by sp_name;
select sp_name, arg_name, comment from db_stored_procedure_args where pkg_name = 'pk_q' order by sp_name, index_of;

evaluate 'Case 3: the package itself: pkg''s';
select pkg_name, comment from db_package where pkg_name = 'pk_q';

drop package pk_q;
drop procedure p_q;
