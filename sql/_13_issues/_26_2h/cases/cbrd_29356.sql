/**
 *  This test case verifies CBRD-29356: MD5 and SHA2 hash only the first N bytes of a multibyte string, where N is
 *  its character count
 *
 *  MD5 and SHA2 passed the character count of a string as the length of the bytes to hash, so a string of
 *  multibyte characters was hashed only over its first bytes. They now pass the byte size, as SHA1 does. Each case
 *  prints the hash and compares it with the standard MD5 or SHA-2 value of the bytes of the string.
 *
 *  Coverage:
 *    Case 1:  MD5 of utf8 strings with the same first character returns their own standard values
 *    Case 2:  SHA2 of utf8 strings with 224, 256, 384, 512 and 0 bits returns the standard values
 *    Case 3:  MD5 and SHA2 of a euckr string return the standard values of its euckr bytes
 *    Case 4:  MD5 and SHA2 of a euckr CHAR value hash its pad characters, which take two bytes each
 *    Case 5:  MD5 and SHA2 of a constant return the same values as of a column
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
select id, md5 (cu), md5 (cu) = decode (id, 1, _utf8'8f8c42cf00dc33588b6b53b38337ad6a', 2, _utf8'9ecdba5aa459e0a840dbd8ddfc0682d0') as std
  from t29356_s order by id;

evaluate 'Case 2: SHA2 of utf8 strings with 224, 256, 384, 512 and 0 bits returns the standard values';
select id, sha2 (cu, 256),
       sha2 (cu, 224) = decode (id, 1, _utf8'399112B647B59AC38FC01AEDC54192C79A391BFA25336BBD860AEBAF',
                                    2, _utf8'6F27FFA0456D750811DA879A25572DC529284FF77FD9A4B2C7C76122') as std_224,
       sha2 (cu, 256) = decode (id, 1, _utf8'29205B39EC5E51163B59ABE55C48C1AA0C52FB2868CAB35E23F9265E473771F4',
                                    2, _utf8'3563A1F2C79186FCD1DF76DDDE47839E56F3732CD94FAEF58FB59B41F60CEDCE') as std_256,
       sha2 (cu, 384) = decode (id, 1, _utf8'2EEC1DBA9502BA12B3F28C03E05BB0B17377D3468A88DCD9179455693E0B213C06D3FBF56DC73F31FDC8D509ADAD571D',
                                    2, _utf8'3B9F6656B59B824E1D726812AB7578C398AD83882CABAC289646DC883E0C39C19429B64F806F9F6867B500B83D65BBB9') as std_384,
       sha2 (cu, 512) = decode (id, 1, _utf8'0D1C41EEC1477130E85068CDA5FE544087F775688AB10535E6CD4F12A4DCA5908D0A2A8AD35D3B5FDA7EC0984F28D39A08AA4C314CDDF40FA8E2C052C8149CD2',
                                    2, _utf8'E51C7FB176805826EA70947695FFCE92215FAA731568A0D2F326D23AB6276C2B72CBEA6F35FD34C3CA785F2A987E4C082A265997B820FE146389548DF59056E6') as std_512,
       sha2 (cu, 0) = sha2 (cu, 256) as zero_is_256
  from t29356_s order by id;

evaluate 'Case 3: MD5 and SHA2 of a euckr string return the standard values of its euckr bytes';
select md5 (ce), md5 (ce) = '85dcf381c029ffebf758e9a3ba8c42b4' as std_md5,
       sha2 (ce, 256) = '3D9417A4B31D1E85999A12212AFA365458E9636E91F743CBEF77401491077734' as std_256
  from t29356_s where id = 1;

evaluate 'Case 4: MD5 and SHA2 of a euckr CHAR value hash its pad characters, which take two bytes each';
select octet_length (cp), md5 (cp), md5 (cp) = 'ae7a1ef123de1551b5b018d39184e634' as std_md5,
       sha2 (cp, 256) = '0AD9ECA1755F9E1954333947D8ECF69F80004C11D35322CEAD8DE06A325136B9' as std_256
  from t29356_s where id = 1;

evaluate 'Case 5: MD5 and SHA2 of a constant return the same values as of a column';
select md5 (_utf8'가나다') = md5 (cu) as same_md5, sha2 (_utf8'가나다', 512) = sha2 (cu, 512) as same_sha2
  from t29356_s where id = 1;

evaluate 'Case 6: the MD5 of two different utf8 strings are two different primary keys';
create table t29356_k (ck char(32) primary key, cv varchar(20) collate utf8_bin);
insert into t29356_k select md5 (cu), cu from t29356_s;
select ck, cv from t29356_k order by cv;

drop table t29356_s, t29356_k;
