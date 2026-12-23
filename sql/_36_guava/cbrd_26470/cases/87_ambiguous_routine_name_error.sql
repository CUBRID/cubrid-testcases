/**
 *  This test case verifies CBRD-26470 (PR #7819): how PL/CSQL reads a name that matches both
 *  <user>.<name> and <package>.<name> (review round 7, Q1).
 *
 *  Before PR #7819 it was ER_FAILED with a hand-written message (without the final period), and
 *  then ER_SP_AMBIGUOUS_NAME. Since CBRD-26072 the routine of the package of the current user is
 *  read first, as in Oracle, and only if there is none the routine of the user.
 *  The user amb87 owns functions q and r and a procedure p, and dba owns a package amb87 with the
 *  members q and p.
 *
 *  Coverage:
 *    Case 1: function call amb87.q()   -> the package function: c87 () returns 2
 *    Case 2: procedure call amb87.p(r) -> the package procedure: d87 () returns amb87.p (package)
 *    Case 3: function call amb87.r()   -> the package has no r: the function r of the user amb87
 *    Case 4: function call amb87.nox() -> neither has nox: not found
 */

--+ server-message on

drop package if exists amb87;

CREATE USER amb87;
CREATE OR REPLACE FUNCTION amb87.q RETURN INT AS BEGIN RETURN 1; END;
CREATE OR REPLACE FUNCTION amb87.r RETURN INT AS BEGIN RETURN 3; END;
CREATE OR REPLACE PROCEDURE amb87.p (r OUT VARCHAR) AS BEGIN r := 'amb87.p (standalone)'; END;
CREATE OR REPLACE PACKAGE amb87 AS FUNCTION q RETURN INT; PROCEDURE p (r OUT VARCHAR); END;
CREATE OR REPLACE PACKAGE BODY amb87 AS
  FUNCTION q RETURN INT AS BEGIN RETURN 2; END;
  PROCEDURE p (r OUT VARCHAR) AS BEGIN r := 'amb87.p (package)'; END;
END;


evaluate 'Case 1: function call amb87.q() -> the package function, 2';
CREATE OR REPLACE FUNCTION c87 RETURN INT AS BEGIN RETURN amb87.q(); END;
select c87 () from db_root;

evaluate 'Case 2: procedure call amb87.p(r); -> the package procedure';
CREATE OR REPLACE FUNCTION d87 RETURN VARCHAR AS r VARCHAR; BEGIN amb87.p(r); RETURN r; END;
select d87 () from db_root;

evaluate 'Case 3: function call amb87.r() -> the function r of the user amb87, 3';
CREATE OR REPLACE FUNCTION e87 RETURN INT AS BEGIN RETURN amb87.r(); END;
select e87 () from db_root;

evaluate 'Case 4: function call amb87.nox() -> not found';
CREATE OR REPLACE FUNCTION f87 RETURN INT AS BEGIN RETURN amb87.nox(); END;


drop function c87, d87, e87;
drop function amb87.q, amb87.r;
drop procedure amb87.p;
drop package if exists amb87;
drop user amb87;

--+ server-message off
