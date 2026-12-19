create table t1(a cfile);
insert into t1 values (char_to_cfile('A')), (char_to_cfile('a'));
prepare stmt from 'select cfile_to_char(a),hex(cfile_to_char(a)) from t1 where cfile_to_char(a) = cast(? as varchar(10) collate iso88591_en_ci) order by 1,2';
set names iso88591 collate iso88591_en_ci;
execute stmt using 'a';
deallocate prepare stmt;
drop table t1;


prepare stmt from 'show collation like ''ut'' collate iso88591_en_ci||? ';
set names iso88591 collate iso88591_en_ci;
execute stmt using 'f8%';
deallocate prepare stmt;

set names utf8;

