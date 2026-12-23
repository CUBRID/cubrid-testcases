/**
 *  This test case verifies CBRD-29137: UPDATE STATISTICS keeps whole long string values in its sample
 *
 *  The statistics scan copied every sampled string value whole, so a column of long values made
 *  UPDATE STATISTICS hold hundreds of megabytes. After the fix a value longer than 1024 bytes is
 *  hashed for the NDV but not kept in the sample, and the histogram is built from the other values.
 *  The size of a stored histogram shows whether long values went into it - the octet length of
 *  histogram_values in _db_histogram.
 *
 *  Coverage:
 *    Case 1:  short values in columns declared long (VARCHAR without length, STRING, VARCHAR(4001)) keep their histograms
 *    Case 2:  a column of short and long values keeps a histogram of the short values only
 *    Case 3:  a column whose values are all long gets a histogram with no value in it
 *    Case 4:  the limit is 1024 bytes - values of 1024 bytes are kept, values of 1025 bytes are not
 *    Case 5:  the limit counts bytes, not characters - 342 characters in 1022 bytes are kept, 343 in 1025 bytes are not
 *    Case 6:  the NULL frequency still counts every row
 *    Case 7:  queries on the columns return the same rows
 */
drop table if exists t_29137_short, t_29137_mix, t_29137_long, t_29137_bnd;

create table t_29137_short (id int, vdef varchar, s string, v4001 varchar(4001));
insert into t_29137_short select rownum, 'v' || mod (rownum, 17), 's' || mod (rownum, 300), 'w' || mod (rownum * 7, 1000)
from db_class a, db_class b, db_class c limit 3000;

-- every 10th row holds a distinct value of 1100 bytes, every 13th of the others is NULL
create table t_29137_mix (id int, m varchar);
insert into t_29137_mix select rownum,
  case when mod (rownum, 10) = 0 then repeat ('L', 1100) || rownum when mod (rownum, 13) = 0 then null else 'm' || mod (rownum, 50) end
from db_class a, db_class b, db_class c limit 3000;

create table t_29137_long (id int, l varchar);
insert into t_29137_long select rownum, repeat ('L', 2000) || mod (rownum, 7) from db_class a, db_class b limit 1000;

-- a Hangul syllable takes 3 bytes in utf8
create table t_29137_bnd (id int, b1024 varchar, b1025 varchar, mb1022 varchar, mb1025 varchar);
insert into t_29137_bnd select rownum, lpad (to_char (mod (rownum, 5)), 1024, 'a'), lpad (to_char (mod (rownum, 5)), 1025, 'a'),
  repeat ('가', 340) || 'k' || mod (rownum, 5), repeat ('가', 341) || 'k' || mod (rownum, 5)
from db_class a, db_class b limit 1000;

update statistics on t_29137_short, t_29137_mix, t_29137_long, t_29137_bnd;

evaluate 'Case 1: short values in columns declared long keep their histograms';
select h.key_attr, octet_length (h.histogram_values) from _db_histogram h, _db_class c
where h.class_of = c.class_of and c.class_name = 't_29137_short' order by 1;

evaluate 'Case 2: a column of short and long values keeps a histogram of the short values only';
select h.key_attr, octet_length (h.histogram_values) from _db_histogram h, _db_class c
where h.class_of = c.class_of and c.class_name = 't_29137_mix' and h.key_attr = 'm';

evaluate 'Case 3: a column whose values are all long gets a histogram with no value in it';
select h.key_attr, octet_length (h.histogram_values) from _db_histogram h, _db_class c
where h.class_of = c.class_of and c.class_name = 't_29137_long' and h.key_attr = 'l';

evaluate 'Case 4: values of 1024 bytes are kept, values of 1025 bytes are not';
select h.key_attr, octet_length (h.histogram_values) from _db_histogram h, _db_class c
where h.class_of = c.class_of and c.class_name = 't_29137_bnd' and h.key_attr in ('b1024', 'b1025') order by 1;

evaluate 'Case 5: the limit counts bytes - 1022 bytes are kept, 1025 bytes are not';
select octet_length (mb1022), char_length (mb1022), octet_length (mb1025), char_length (mb1025) from t_29137_bnd where id = 1;
select h.key_attr, octet_length (h.histogram_values) from _db_histogram h, _db_class c
where h.class_of = c.class_of and c.class_name = 't_29137_bnd' and h.key_attr in ('mb1022', 'mb1025') order by 1;

evaluate 'Case 6: the NULL frequency still counts every row';
select attr_name, null_frequency from db_histogram where class_name = 't_29137_mix' order by 1;
select count (*) from t_29137_mix where m is null;

evaluate 'Case 7: queries on the columns return the same rows';
select count (*) from t_29137_mix where m = 'm3';
select count (*) from t_29137_mix where m = repeat ('L', 1100) || '10';
select count (*) from t_29137_mix where m < 'm2';
select count (*) from t_29137_long where l = repeat ('L', 2000) || '3';
select count (*) from t_29137_bnd where b1025 < lpad ('2', 1025, 'a');

drop table t_29137_short, t_29137_mix, t_29137_long, t_29137_bnd;
