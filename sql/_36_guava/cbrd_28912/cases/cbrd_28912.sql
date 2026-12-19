/**
 *  This test case verifies CBRD-28912: LOWER and UPPER of a UTF-8 string convert an ASCII byte through the case table
 *  of the alphabet without decoding it
 *
 *  The engine PR adds that shortcut to the conversion of one UTF-8 character. It applies to a byte below 0x80 when the
 *  case table maps one code point to one, and it takes the general path for every other character and for an alphabet
 *  that maps one code point to several, such as UPPER of the German collation. No result changes, so a build without
 *  the change prints the same answer.
 *
 *  The cases run the collations of the locales that CTP builds, because the alphabet of the collation decides what an
 *  ASCII letter becomes: utf8_bin has an alphabet of ASCII only, utf8_de_exp turns a sharp s into two letters in UPPER,
 *  utf8_tr_cs maps the ASCII letters i and I to letters outside ASCII, and utf8_es_cs is a Latin alphabet with the
 *  letters of Spanish. The names of tables and columns take the same shortcut, but only in a database of a UTF-8
 *  charset, which the database of this suite is not, so the TC of this issue under shell checks them.
 *
 *  Coverage:
 *    Case 1:  every printable ASCII character, one string per collation and per function
 *    Case 2:  ASCII strings, with the edges of the letter ranges
 *    Case 3:  strings that mix ASCII and non-ASCII letters
 *    Case 4:  strings of non-ASCII letters only
 *    Case 5:  the sharp s and the length of the result
 *    Case 6:  the four i letters of Turkish
 *    Case 7:  empty and NULL strings, and the values of a column
 */

set names utf8;
drop table if exists ta;
create table ta (ca int, cb varchar(60));
insert into ta select rownum + 31, null from db_class a, db_class b, db_class c limit 95;
insert into ta values (1, 'Hello World 123'), (2, 'MiXeD CaSe Wörld ÀÉÎ'), (3, ''), (4, null), (5, 'straße ǅ İ ı Σ ñ Ñ');


evaluate 'Case 1: every printable ASCII character, one string per collation and per function';
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), chr(ca using utf8)) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), lower(chr(ca using utf8))) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), upper(chr(ca using utf8))) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), lower(chr(ca using utf8) collate utf8_de_exp)) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), upper(chr(ca using utf8) collate utf8_de_exp)) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), lower(chr(ca using utf8) collate utf8_tr_cs)) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), upper(chr(ca using utf8) collate utf8_tr_cs)) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), lower(chr(ca using utf8) collate utf8_es_cs)) as x from ta where ca between 32 and 126) d;
select group_concat(x order by x separator ' ') from (select concat (lpad (ca, 3, '0'), upper(chr(ca using utf8) collate utf8_es_cs)) as x from ta where ca between 32 and 126) d;


evaluate 'Case 2: ASCII strings, with the edges of the letter ranges';
select lower('Hello World 123 @AZ[`az{'), upper('Hello World 123 @AZ[`az{');
select lower('Hello World 123 @AZ[`az{' collate utf8_de_exp), upper('Hello World 123 @AZ[`az{' collate utf8_de_exp);
select lower('Hello World 123 @AZ[`az{' collate utf8_tr_cs), upper('Hello World 123 @AZ[`az{' collate utf8_tr_cs);
select lower('Hello World 123 @AZ[`az{' collate utf8_es_cs), upper('Hello World 123 @AZ[`az{' collate utf8_es_cs);


evaluate 'Case 3: strings that mix ASCII and non-ASCII letters';
select lower('Hello Wörld ÀÉÎ ß Straße'), upper('Hello Wörld àéî ß Straße');
select lower('Hello Wörld ÀÉÎ ß Straße' collate utf8_de_exp), upper('Hello Wörld àéî ß Straße' collate utf8_de_exp);
select lower('Hello Wörld ÀÉÎ ß Straße' collate utf8_tr_cs), upper('Hello Wörld àéî ß Straße' collate utf8_tr_cs);
select lower('Hello Wörld ÀÉÎ ß Straße' collate utf8_es_cs), upper('Hello Wörld àéî ß Straße' collate utf8_es_cs);


evaluate 'Case 4: strings of non-ASCII letters only';
select lower('ÀÉÎÕÜ'), upper('àéîõü');
select lower('ÀÉÎÕÜ' collate utf8_de_exp), upper('àéîõü' collate utf8_de_exp);
select lower('ÀÉÎÕÜ' collate utf8_tr_cs), upper('àéîõü' collate utf8_tr_cs);
select lower('ÀÉÎÕÜ ÑÇ' collate utf8_es_cs), upper('àéîõü ñç' collate utf8_es_cs);


evaluate 'Case 5: the sharp s and the length of the result';
select upper('straße' collate utf8_de_exp), char_length(upper('straße' collate utf8_de_exp));
select upper('ß' collate utf8_de_exp), lower('SS' collate utf8_de_exp), char_length(upper('ßßß' collate utf8_de_exp));
select upper('straße' collate utf8_es_cs), char_length(upper('straße' collate utf8_es_cs));
select upper('aßb' collate utf8_de_exp), upper('ABß' collate utf8_de_exp), upper('ßab' collate utf8_de_exp);


evaluate 'Case 6: the four i letters of Turkish';
select lower('iıİI' collate utf8_tr_cs), upper('iıİI' collate utf8_tr_cs);
select lower('IİıiTITLE' collate utf8_tr_cs), upper('IİıiTitle' collate utf8_tr_cs);
select lower('iıİI'), upper('iıİI');


evaluate 'Case 7: empty and NULL strings, and the values of a column';
select lower(''), upper(''), lower(cast(null as varchar)), upper(cast(null as varchar));
select ca, lower(cb), upper(cb) from ta where ca < 6 order by ca;
select ca, lower(cb collate utf8_de_exp), upper(cb collate utf8_de_exp) from ta where ca < 6 order by ca;
select ca, lower(cb collate utf8_tr_cs), upper(cb collate utf8_tr_cs) from ta where ca < 6 order by ca;


drop table ta;
set names utf8;
