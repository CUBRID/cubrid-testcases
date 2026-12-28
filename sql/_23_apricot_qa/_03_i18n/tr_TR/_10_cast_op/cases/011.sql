--+ holdcas on;
set names utf8;
set system parameters 'intl_number_lang = tr_TR';
set system parameters 'intl_date_lang = tr_TR';
create table t1 (i int unique, b1 bfile, c1 cfile);
--test
insert into t1 values (1,bit_to_bfile(X'C4E3BAC3'),char_to_cfile('tr_Çç_Ğğ_İı_Öö_Şş_Üü你好'));
--test
insert into t1 values (2,bit_to_bfile(X'E4B8A5'),char_to_cfile('test你好Çç_Ğğ_İı_Öö_Şş_Üü'));
--test
select i, bfile_to_bit(b1), cfile_to_char(c1) from t1 order by 1;
drop table t1;
set system parameters 'intl_date_lang = en_US';
set system parameters 'intl_number_lang = en_US';
set names utf8;
commit;
--+ holdcas off;
