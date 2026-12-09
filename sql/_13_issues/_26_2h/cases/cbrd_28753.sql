/**
 *  This test case verifies CBRD-28753: an IN list of more than 16 constants on a column without an index
 *
 *  Such a list arrives at the scan as an OR of equalities on the column. The page batch took an OR only up
 *  to 16 disjuncts and left a longer one to the row path, which compares the disjuncts one by one for every
 *  row. A longer OR of equalities on one column is now the list of an IN leaf. The cases check that the
 *  rows are the same as before for lists around that length, of each column type, with NULL, duplicate and
 *  host variable values, and beside other conditions.
 *
 *  Coverage:
 *    Case 1:  INTEGER lists of 16, 17, 64 and 300 values, with and without a matching value
 *    Case 2:  a list with NULL and duplicate values
 *    Case 3:  BIGINT, SMALLINT and DATE columns
 *    Case 4:  VARCHAR and CHAR columns, values with trailing spaces
 *    Case 5:  a column of a collation that ignores case
 *    Case 6:  a list of host variables
 *    Case 7:  a list beside other conditions under AND and OR
 *    Case 8:  NOT IN with a long list
 *    Case 9:  a list whose constants are not of the column type
 *    Case 10: a list on a column that has NULL in every row it could match
 */
drop table if exists t_28753;

create table t_28753 (id int primary key, a int, b bigint, sh smallint, d date, s varchar (20), c char (6),
                      ci varchar (20) collate utf8_en_ci, n int);
insert into t_28753
select rownum, mod (rownum, 50), cast (mod (rownum, 50) as bigint) * 10000000000, mod (rownum, 30),
       date '2026-01-01' + mod (rownum, 40), 'v' || mod (rownum, 40), 'c' || mod (rownum, 25),
       case mod (rownum, 2) when 0 then 'Key' else 'key' end || mod (rownum, 20),
       case when mod (rownum, 7) = 0 then null else mod (rownum, 50) end
  from db_class x, db_class y limit 300;

evaluate 'Case 1: INTEGER lists of 16, 17, 64 and 300 values, with and without a matching value';
select count (*), min (id), max (id) from t_28753 where a in (40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55);
select count (*), min (id), max (id) from t_28753 where a in (40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56);
select count (*), min (id), max (id) from t_28753 where a in (45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108);
select count (*), min (id), max (id) from t_28753 where a in (48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122, 123, 124, 125, 126, 127, 128, 129, 130, 131, 132, 133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143, 144, 145, 146, 147, 148, 149, 150, 151, 152, 153, 154, 155, 156, 157, 158, 159, 160, 161, 162, 163, 164, 165, 166, 167, 168, 169, 170, 171, 172, 173, 174, 175, 176, 177, 178, 179, 180, 181, 182, 183, 184, 185, 186, 187, 188, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198, 199, 200, 201, 202, 203, 204, 205, 206, 207, 208, 209, 210, 211, 212, 213, 214, 215, 216, 217, 218, 219, 220, 221, 222, 223, 224, 225, 226, 227, 228, 229, 230, 231, 232, 233, 234, 235, 236, 237, 238, 239, 240, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250, 251, 252, 253, 254, 255, 256, 257, 258, 259, 260, 261, 262, 263, 264, 265, 266, 267, 268, 269, 270, 271, 272, 273, 274, 275, 276, 277, 278, 279, 280, 281, 282, 283, 284, 285, 286, 287, 288, 289, 290, 291, 292, 293, 294, 295, 296, 297, 298, 299, 300, 301, 302, 303, 304, 305, 306, 307, 308, 309, 310, 311, 312, 313, 314, 315, 316, 317, 318, 319, 320, 321, 322, 323, 324, 325, 326, 327, 328, 329, 330, 331, 332, 333, 334, 335, 336, 337, 338, 339, 340, 341, 342, 343, 344, 345, 346, 347);
select count (*) from t_28753 where a in (100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119);
select id, a from t_28753 where a in (0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38) and id <= 60 order by id;

evaluate 'Case 2: a list with NULL and duplicate values';
select count (*) from t_28753 where a in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, null, 3, 3, 3);
select count (*) from t_28753 where a in (null, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119);

evaluate 'Case 3: BIGINT, SMALLINT and DATE columns';
select count (*), min (b), max (b) from t_28753 where b in (300000000000, 310000000000, 320000000000, 330000000000, 340000000000, 350000000000, 360000000000, 370000000000, 380000000000, 390000000000, 400000000000, 410000000000, 420000000000, 430000000000, 440000000000, 450000000000, 460000000000, 470000000000, 480000000000, 490000000000);
select count (*), min (sh), max (sh) from t_28753 where sh in (20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44);
select count (*), min (d), max (d) from t_28753 where d in (date '2026-01-01', date '2026-01-02', date '2026-01-03', date '2026-01-04', date '2026-01-05', date '2026-01-06', date '2026-01-07', date '2026-01-08', date '2026-01-09', date '2026-01-10', date '2026-01-11', date '2026-01-12', date '2026-01-13', date '2026-01-14', date '2026-01-15', date '2026-01-16', date '2026-01-17', date '2026-01-18', date '2026-01-19', date '2026-01-20');

evaluate 'Case 4: VARCHAR and CHAR columns, values with trailing spaces';
select count (*), min (s), max (s) from t_28753 where s in ('v30', 'v31', 'v32', 'v33', 'v34', 'v35', 'v36', 'v37', 'v38', 'v39', 'v40', 'v41', 'v42', 'v43', 'v44', 'v45', 'v46', 'v47', 'v48', 'v49');
select count (*), min (s), max (s) from t_28753 where s in ('v100', 'v101', 'v102', 'v103', 'v104', 'v105', 'v106', 'v107', 'v108', 'v109', 'v110', 'v111', 'v112', 'v113', 'v114', 'v115', 'v116', 'v117', 'v1 ', 'v2  ');
select count (*), min (c), max (c) from t_28753 where c in ('c10', 'c11', 'c12', 'c13', 'c14', 'c15', 'c16', 'c17', 'c18', 'c19', 'c20', 'c21', 'c22', 'c23', 'c24', 'c25', 'c26', 'c27', 'c28', 'c29');

evaluate 'Case 5: a column of a collation that ignores case';
select count (*), min (lower (ci)), max (lower (ci)) from t_28753 where ci in ('KEY0', 'KEY1', 'KEY2', 'KEY3', 'KEY4', 'KEY5', 'KEY6', 'KEY7', 'KEY8', 'KEY9', 'KEY10', 'KEY11', 'KEY12', 'KEY13', 'KEY14', 'KEY15', 'KEY16', 'KEY17');

evaluate 'Case 6: a list of host variables';
prepare st_28753 from 'select count (*), min (id), max (id) from t_28753 where a in (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';
execute st_28753 using 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49;
execute st_28753 using 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119;
execute st_28753 using 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, null, 5;
deallocate prepare st_28753;

evaluate 'Case 7: a list beside other conditions under AND and OR';
select count (*) from t_28753 where id > 100 and a in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24) and s <> 'v3';
select count (*) from t_28753 where a in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19) or id = 299;
select count (*) from t_28753 where (a in (10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29) or sh = 29) and id < 250;

evaluate 'Case 8: NOT IN with a long list';
select count (*) from t_28753 where a not in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29);
select count (*) from t_28753 where n not in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29);

evaluate 'Case 9: a list whose constants are not of the column type';
select count (*) from t_28753 where a in (10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 1.5, 2.0);
select count (*) from t_28753 where a in ('0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12', '13', '14', '15', '16', '17', '18', '19');

evaluate 'Case 10: a list on a column that has NULL in every row it could match';
select count (*), count (n) from t_28753 where n in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19);
select count (*) from t_28753 where n in (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19) or n is null;

drop table t_28753;
