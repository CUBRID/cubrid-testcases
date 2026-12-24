/**
 *  This test case verifies CBRD-29142: DELETE FROM ALL on a superclass whose subclasses have LOB columns stopped the
 *  server when the XASL stream buffer moved while the LOB column lists of the subclasses were saved
 *
 *  For each subclass the client saves the list of its LOB column ids in the XASL stream and writes the offset of the
 *  list into a slot reserved before the loop. The slot was written through a pointer taken before the loop, so when
 *  saving a list made the stream buffer grow and move (realloc), the offsets went to the freed buffer and the new
 *  buffer kept garbage. The server read the garbage as offsets and stopped (SIGSEGV), or in a release build could
 *  fail with an internal error. Now each offset is written at its slot found from the start of the current buffer.
 *
 *  Whether the buffer moves depends on the plan size and on the memory of the client, so the cases use plans that
 *  grew the buffer inside the loop in the builds tried: 10 subclasses with 600 BFILE columns each, and the 54
 *  subclasses with 10 BFILE columns each of the issue. Before the fix the first DELETE FROM ALL stopped the server.
 *
 *  p_29142_make () makes <pfx>_p and <n> subclasses <pfx>_c1 .. <pfx>_c<n> under it, each with <ncol> BFILE columns
 *  b0 .. b<ncol-1>, and inserts into each subclass one row with id = i and values in b0 and in the last column.
 *  p_29142_make_mixed () does the same, but gives each subclass with an even i one INT column x and no LOB column,
 *  so the subclasses have different LOB column lists: a list saved for one subclass and read for another one would
 *  give the server LOB column ids that the subclass does not have, and a subclass without a LOB column has an empty
 *  list.
 *
 *  Coverage:
 *    Case 1:  DELETE FROM ALL with 10 subclasses of 600 BFILE columns deletes the 10 rows
 *    Case 2:  DELETE FROM ALL with 54 subclasses of 10 BFILE columns deletes the 54 rows
 *    Case 3:  DELETE FROM ALL with a WHERE clause on the plan of Case 1 deletes only the matching rows, and the
 *             BFILE values of the remaining rows are still read back from the first and the last column
 *    Case 4:  DELETE FROM ALL with subclasses of which every second one has no LOB column (54 subclasses of 10 BFILE
 *             columns, then 10 subclasses of 600 BFILE columns) deletes all the rows; a list written to the slot of
 *             another subclass is caught here, which Cases 1-3 do not catch as all their subclasses have the same
 *             LOB columns
 */

create or replace procedure p_29142_make (pfx varchar, n int, ncol int) as
  cols varchar(32767) := '';
begin
  execute immediate 'create table ' || pfx || '_p (id int)';
  for j in 0 .. ncol - 1 loop
    if j > 0 then
      cols := cols || ', ';
    end if;
    cols := cols || 'b' || j || ' bfile';
  end loop;
  for i in 1 .. n loop
    execute immediate 'create table ' || pfx || '_c' || i || ' under ' || pfx || '_p (' || cols || ')';
    execute immediate 'insert into ' || pfx || '_c' || i || ' (id, b0, b' || (ncol - 1)
                      || ') values (?, bit_to_bfile (x''4141''), bit_to_bfile (x''4242''))' using i;
  end loop;
end;

create or replace procedure p_29142_make_mixed (pfx varchar, n int, ncol int) as
  cols varchar(32767) := '';
begin
  execute immediate 'create table ' || pfx || '_p (id int)';
  for j in 0 .. ncol - 1 loop
    if j > 0 then
      cols := cols || ', ';
    end if;
    cols := cols || 'b' || j || ' bfile';
  end loop;
  for i in 1 .. n loop
    if mod (i, 2) = 0 then
      execute immediate 'create table ' || pfx || '_c' || i || ' under ' || pfx || '_p (x int)';
      execute immediate 'insert into ' || pfx || '_c' || i || ' (id, x) values (?, ?)' using i, i;
    else
      execute immediate 'create table ' || pfx || '_c' || i || ' under ' || pfx || '_p (' || cols || ')';
      execute immediate 'insert into ' || pfx || '_c' || i || ' (id, b0, b' || (ncol - 1)
                        || ') values (?, bit_to_bfile (x''4141''), bit_to_bfile (x''4242''))' using i;
    end if;
  end loop;
end;

create or replace procedure p_29142_drop (pfx varchar, n int) as
begin
  for i in 1 .. n loop
    execute immediate 'drop table if exists ' || pfx || '_c' || i;
  end loop;
  execute immediate 'drop table if exists ' || pfx || '_p';
end;

call p_29142_drop ('t29142a', 10);
call p_29142_drop ('t29142b', 54);
call p_29142_drop ('t29142c', 54);
call p_29142_drop ('t29142d', 10);


-- Case 1: 10 subclasses of 600 BFILE columns: 10 rows deleted
call p_29142_make ('t29142a', 10, 600);
select count(*) from all t29142a_p;
delete from all t29142a_p;
select count(*) from all t29142a_p;


-- Case 2: 54 subclasses of 10 BFILE columns: 54 rows deleted
call p_29142_make ('t29142b', 54, 10);
select count(*) from all t29142b_p;
delete from all t29142b_p;
select count(*) from all t29142b_p;


-- Case 3: the plan of Case 1 with a WHERE clause: only the rows with even id are deleted, the others keep their values
call p_29142_drop ('t29142a', 10);
call p_29142_make ('t29142a', 10, 600);
delete from all t29142a_p where mod (id, 2) = 0;
select id from all t29142a_p order by id;
select id, bfile_to_bit (b0), bfile_to_bit (b599) from t29142a_c1;
select id, bfile_to_bit (b0), bfile_to_bit (b599) from t29142a_c9;
select count(*) from t29142a_c10;



-- Case 4: every second subclass has no LOB column: 54 and then 10 rows deleted
call p_29142_make_mixed ('t29142c', 54, 10);
select count(*) from all t29142c_p;
delete from all t29142c_p;
select count(*) from all t29142c_p;
call p_29142_make_mixed ('t29142d', 10, 600);
select count(*) from all t29142d_p;
delete from all t29142d_p;
select count(*) from all t29142d_p;


call p_29142_drop ('t29142a', 10);
call p_29142_drop ('t29142b', 54);
call p_29142_drop ('t29142c', 54);
call p_29142_drop ('t29142d', 10);
drop procedure p_29142_make_mixed;
drop procedure p_29142_make;
drop procedure p_29142_drop;
