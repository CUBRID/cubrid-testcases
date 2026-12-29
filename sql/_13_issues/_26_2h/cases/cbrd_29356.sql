/**
 *  This test case verifies CBRD-29356: MD5 and SHA2 hash only the first N bytes of a multibyte string, where N is
 *  its character count
 *
 *  MD5 and SHA2 passed the character count of a string as the length of the bytes to hash, so a string of
 *  multibyte characters was hashed only over its first bytes. They now pass the byte size, as SHA1 does. Each case
 *  prints the hashes, and the answer file holds the standard MD5 and SHA-2 values of the bytes of each string.
 *
 *  Coverage:
 *    Case 1:  MD5 of utf8 strings with the same first character returns their own standard values
 *    Case 2:  SHA2 of utf8 strings with 224, 256, 384, 512 and 0 bits returns the standard values
 *    Case 3:  MD5 and SHA2 of a euckr string return the standard values of its euckr bytes
 *    Case 4:  MD5 and SHA2 of a euckr CHAR value hash its pad characters, which take two bytes each
 *    Case 5:  MD5 and SHA2 of a constant return the standard values
 *    Case 6:  the MD5 of two different utf8 strings are two different primary keys
 */

drop table if exists t29356_s, t29356_k;

create table t29356_s (
  id int primary key,
  cu varchar(20) collate utf8_bin,
  ce varchar(20) collate euckr_bin,
  cp char(16) collate euckr_bin
);

-- 1 and 2 share the first character, so a hash of the first character only gives them the same value
insert into t29356_s values (1, _utf8'가나다', _utf8'가나다', 'abc');
insert into t29356_s values (2, _utf8'가나라', _utf8'가나라', 'abc');

evaluate 'Case 1: MD5 of utf8 strings with the same first character returns their own standard values';
select id, md5 (cu) from t29356_s order by id;

evaluate 'Case 2: SHA2 of utf8 strings with 224, 256, 384, 512 and 0 bits returns the standard values';
select id, sha2 (cu, 224) from t29356_s order by id;
select id, sha2 (cu, 256) from t29356_s order by id;
select id, sha2 (cu, 384) from t29356_s order by id;
select id, sha2 (cu, 512) from t29356_s order by id;
select id, sha2 (cu, 0) from t29356_s order by id;

evaluate 'Case 3: MD5 and SHA2 of a euckr string return the standard values of its euckr bytes';
select md5 (ce), sha2 (ce, 256) from t29356_s where id = 1;

evaluate 'Case 4: MD5 and SHA2 of a euckr CHAR value hash its pad characters, which take two bytes each';
select octet_length (cp), md5 (cp), sha2 (cp, 256) from t29356_s where id = 1;

evaluate 'Case 5: MD5 and SHA2 of a constant return the standard values';
select md5 (_utf8'가나다'), sha2 (_utf8'가나다', 512) from db_root;

evaluate 'Case 6: the MD5 of two different utf8 strings are two different primary keys';
create table t29356_k (ck char(32) primary key, cv varchar(20) collate utf8_bin);
insert into t29356_k select md5 (cu), cu from t29356_s;
select ck, cv from t29356_k order by cv;

drop table t29356_s, t29356_k;
