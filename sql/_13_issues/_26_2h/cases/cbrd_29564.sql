/**
 *  This test case verifies CBRD-29564: LPAD and RPAD computed the size of their result in an int
 *
 *  With a pad string of multibyte characters and a large length the size passed the int range. The buffer was then too
 *  small and the server stopped with SIGSEGV, or the allocation failed with an out of memory error. The limits on the
 *  length and on the size were checked only after the result had been built. Both are now checked before the buffer is
 *  allocated, so these calls end with the error of the limit.
 *
 *  Coverage:
 *    Case 1:  a constant padded to a length whose size passes 4 GB
 *    Case 2:  a column padded to that length, which the server computes
 *    Case 3:  a length inside the largest precision whose size passes 2 GB
 *    Case 4:  the last size that string_max_size_bytes allows, and the first that it refuses
 *    Case 5:  a large length with a pad string of single byte characters
 *    Case 6:  results inside the limit: pad strings of one and of several characters, no pad string, a source that is cut
 *    Case 7:  a length of zero, a negative length and NULL arguments
 */

set system parameters 'string_max_size_bytes=1048576';

drop table if exists t;
create table t (c varchar (10) charset utf8);
insert into t values ('a');

evaluate 'Case 1: a constant padded to a length whose size passes 4 GB; result = an error for each';
select char_length (lpad (_utf8'a', 1431655767, _utf8'가'));
select char_length (rpad (_utf8'a', 1431655767, _utf8'가'));

evaluate 'Case 2: a column padded to that length, which the server computes; result = an error for each';
select char_length (lpad (c, 1431655767, _utf8'가')) from t;
select char_length (rpad (c, 1431655767, _utf8'가')) from t;

evaluate 'Case 3: a length inside the largest precision whose size passes 2 GB; result = an error for each';
select char_length (lpad (c, 800000000, _utf8'가')) from t;
select char_length (rpad (c, 800000000, _utf8'가')) from t;

evaluate 'Case 4: the last size that string_max_size_bytes allows, and the first that it refuses; result = 349526 and 1048576 twice, then an error twice';
select char_length (lpad (c, 349526, _utf8'가')) n, octet_length (lpad (c, 349526, _utf8'가')) b from t;
select char_length (rpad (c, 349526, _utf8'가')) n, octet_length (rpad (c, 349526, _utf8'가')) b from t;
select char_length (lpad (c, 349527, _utf8'가')) from t;
select char_length (rpad (c, 349527, _utf8'가')) from t;

evaluate 'Case 5: a large length with a pad string of single byte characters; result = an error for each';
select char_length (lpad (c, 1000000000, _utf8'x')) from t;
select char_length (rpad (c, 2000000000, _utf8'xy')) from t;

evaluate 'Case 6: results inside the limit; result = the padded strings, and abc for a source that is cut';
select lpad (c, 6, _utf8'가') l, rpad (c, 6, _utf8'가') r from t;
select lpad (c, 6, _utf8'가나') l, rpad (c, 6, _utf8'가나') r from t;
select lpad (c, 7, _utf8'가나') l, rpad (c, 7, _utf8'가나') r from t;
select concat ('[', lpad (c, 4), ']') l, concat ('[', rpad (c, 4), ']') r from t;
select lpad (_utf8'abc가나다', 3, _utf8'x') l, rpad (_utf8'abc가나다', 3, _utf8'x') r;
select lpad (_utf8'가나다abc', 2, _utf8'x') l, rpad (_utf8'가나다abc', 2, _utf8'x') r;
select lpad (c, 1, _utf8'가') l, rpad (c, 1, _utf8'가') r from t;

evaluate 'Case 7: a length of zero, a negative length and NULL arguments; result = null in every column';
select lpad (c, 0, _utf8'가') a, rpad (c, -1, _utf8'가') b, lpad (c, null, _utf8'가') d, rpad (c, 3, null) e from t;
select lpad (cast (null as varchar (10) charset utf8), 3, _utf8'가') a from t;

drop table t;
set system parameters 'string_max_size_bytes=default';
