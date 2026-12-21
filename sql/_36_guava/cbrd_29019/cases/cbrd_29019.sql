/**
 *  This test case verifies CBRD-29019: Keep the row order of an ordered list in a parallel list scan by assigning contiguous sector ranges to the workers
 *
 *  A block that reads the list of an ordered view in order, such as INSERT SELECT or row_number() over (), scanned
 *  that list serially. Now each worker reads one range of contiguous pages of the list, and the lists of the workers
 *  are connected in the order of the ranges, so the scan runs in parallel and keeps the order of the list. The trace
 *  of such a scan shows gather: ordered list. A list whose pages are not in the order of its page chain, such as a
 *  list of UNION ALL with rows copied after connected lists, is read serially.
 *
 *  Each case prints the row count and the order-sensitive signature sum of the row number times a, where the row
 *  number is the AUTO_INCREMENT key, row_number() or ROWNUM, and then the same values from a NO_PARALLEL_SCAN twin.
 *  Column a and id make the sort order unique. The cases with a trace print it for the first query only.
 *  The second operand of UNION ALL in Case 9 is a parallel heap scan without ORDER BY, whose rows come in no fixed
 *  order, so Case 9 signs the rows of the first operand and checks the second by where its rows start and by a sum
 *  that does not depend on the order. A hash join whose build spilled joins the rows of the spilled partitions after
 *  the scan, out of the order of the list even when the scan is serial, so its driving scan runs in parallel without
 *  keeping the order and Case 13 prints values that do not depend on the order.
 *
 *  Coverage:
 *    Case 1:  INSERT SELECT from an ordered view scans the list in parallel in its order
 *    Case 2:  row_number() over () over an ordered view scans the list in parallel in its order
 *    Case 3:  ROWNUM over a view that forwards an ordered view - the forwarding view scans the list in parallel in its order
 *    Case 4:  INSERT SELECT that drives a hash join with an ordered view scans the list in parallel in its order
 *    Case 5:  INSERT SELECT that drives a nested loop join with an ordered view scans the list in parallel in its order
 *    Case 6:  INSERT SELECT from an ordered view of rows wider than a page keeps the order across the ranges
 *    Case 7:  a filter that only the rows of the first range pass keeps the order when the other ranges give no rows
 *    Case 8:  a small ordered list read with more workers than it has sectors keeps the order
 *    Case 9:  INSERT SELECT through a view of UNION ALL whose second operand is a parallel heap scan keeps the order of the operands
 *    Case 10: INSERT SELECT through a view of UNION ALL whose second operand has a few rows keeps the order of the operands
 *    Case 11: a view of UNION ALL whose rows were copied after connected lists reads the list of UNION ALL serially in its order
 *    Case 12: a session variable in the WHERE clause of a hierarchical query over a forwarding view follows the order of the view
 *    Case 13: INSERT SELECT that drives a hash join whose build spilled scans the list in parallel without keeping its order
 */
drop table if exists t_ord, t_key, t_wide, t_res;

-- 20000 rows with eight incompressible md5 strings each: about 470 heap pages and a temp list of a few hundred pages
-- for each ordered view, past the parallel scan threshold of 32 pages under CTP test_mode=yes
create table t_ord (id int primary key, a int, c int, pid int, b varchar(256));
insert into t_ord
select rownum, mod(rownum * 7919, 100003), mod(rownum, 10), rownum / 2, concat(md5(rownum), md5(rownum + 1), md5(rownum + 2), md5(rownum + 3), md5(rownum + 4), md5(rownum + 5), md5(rownum + 6), md5(rownum + 7))
from db_class x, db_class y, db_class z limit 20000;
update statistics on t_ord;

-- the keys of t_ord for the joins of Cases 4 and 5
create table t_key (id int primary key, d int);
insert into t_key select id, c from t_ord;
update statistics on t_key;

-- 800 rows of up to 600 incompressible md5 strings, up to 19200 bytes, so that many rows of a list of t_wide span pages
create table t_wide (id int primary key, a int, w varchar(20000));
insert into t_wide select id, a, substr(concat(concat(concat(md5(id+0), md5(id+1), md5(id+2), md5(id+3), md5(id+4), md5(id+5), md5(id+6), md5(id+7), md5(id+8), md5(id+9), md5(id+10), md5(id+11), md5(id+12), md5(id+13), md5(id+14), md5(id+15), md5(id+16), md5(id+17), md5(id+18), md5(id+19)), concat(md5(id+20), md5(id+21), md5(id+22), md5(id+23), md5(id+24), md5(id+25), md5(id+26), md5(id+27), md5(id+28), md5(id+29), md5(id+30), md5(id+31), md5(id+32), md5(id+33), md5(id+34), md5(id+35), md5(id+36), md5(id+37), md5(id+38), md5(id+39)), concat(md5(id+40), md5(id+41), md5(id+42), md5(id+43), md5(id+44), md5(id+45), md5(id+46), md5(id+47), md5(id+48), md5(id+49), md5(id+50), md5(id+51), md5(id+52), md5(id+53), md5(id+54), md5(id+55), md5(id+56), md5(id+57), md5(id+58), md5(id+59)), concat(md5(id+60), md5(id+61), md5(id+62), md5(id+63), md5(id+64), md5(id+65), md5(id+66), md5(id+67), md5(id+68), md5(id+69), md5(id+70), md5(id+71), md5(id+72), md5(id+73), md5(id+74), md5(id+75), md5(id+76), md5(id+77), md5(id+78), md5(id+79)), concat(md5(id+80), md5(id+81), md5(id+82), md5(id+83), md5(id+84), md5(id+85), md5(id+86), md5(id+87), md5(id+88), md5(id+89), md5(id+90), md5(id+91), md5(id+92), md5(id+93), md5(id+94), md5(id+95), md5(id+96), md5(id+97), md5(id+98), md5(id+99)), concat(md5(id+100), md5(id+101), md5(id+102), md5(id+103), md5(id+104), md5(id+105), md5(id+106), md5(id+107), md5(id+108), md5(id+109), md5(id+110), md5(id+111), md5(id+112), md5(id+113), md5(id+114), md5(id+115), md5(id+116), md5(id+117), md5(id+118), md5(id+119))), concat(concat(md5(id+120), md5(id+121), md5(id+122), md5(id+123), md5(id+124), md5(id+125), md5(id+126), md5(id+127), md5(id+128), md5(id+129), md5(id+130), md5(id+131), md5(id+132), md5(id+133), md5(id+134), md5(id+135), md5(id+136), md5(id+137), md5(id+138), md5(id+139)), concat(md5(id+140), md5(id+141), md5(id+142), md5(id+143), md5(id+144), md5(id+145), md5(id+146), md5(id+147), md5(id+148), md5(id+149), md5(id+150), md5(id+151), md5(id+152), md5(id+153), md5(id+154), md5(id+155), md5(id+156), md5(id+157), md5(id+158), md5(id+159)), concat(md5(id+160), md5(id+161), md5(id+162), md5(id+163), md5(id+164), md5(id+165), md5(id+166), md5(id+167), md5(id+168), md5(id+169), md5(id+170), md5(id+171), md5(id+172), md5(id+173), md5(id+174), md5(id+175), md5(id+176), md5(id+177), md5(id+178), md5(id+179)), concat(md5(id+180), md5(id+181), md5(id+182), md5(id+183), md5(id+184), md5(id+185), md5(id+186), md5(id+187), md5(id+188), md5(id+189), md5(id+190), md5(id+191), md5(id+192), md5(id+193), md5(id+194), md5(id+195), md5(id+196), md5(id+197), md5(id+198), md5(id+199)), concat(md5(id+200), md5(id+201), md5(id+202), md5(id+203), md5(id+204), md5(id+205), md5(id+206), md5(id+207), md5(id+208), md5(id+209), md5(id+210), md5(id+211), md5(id+212), md5(id+213), md5(id+214), md5(id+215), md5(id+216), md5(id+217), md5(id+218), md5(id+219)), concat(md5(id+220), md5(id+221), md5(id+222), md5(id+223), md5(id+224), md5(id+225), md5(id+226), md5(id+227), md5(id+228), md5(id+229), md5(id+230), md5(id+231), md5(id+232), md5(id+233), md5(id+234), md5(id+235), md5(id+236), md5(id+237), md5(id+238), md5(id+239))), concat(concat(md5(id+240), md5(id+241), md5(id+242), md5(id+243), md5(id+244), md5(id+245), md5(id+246), md5(id+247), md5(id+248), md5(id+249), md5(id+250), md5(id+251), md5(id+252), md5(id+253), md5(id+254), md5(id+255), md5(id+256), md5(id+257), md5(id+258), md5(id+259)), concat(md5(id+260), md5(id+261), md5(id+262), md5(id+263), md5(id+264), md5(id+265), md5(id+266), md5(id+267), md5(id+268), md5(id+269), md5(id+270), md5(id+271), md5(id+272), md5(id+273), md5(id+274), md5(id+275), md5(id+276), md5(id+277), md5(id+278), md5(id+279)), concat(md5(id+280), md5(id+281), md5(id+282), md5(id+283), md5(id+284), md5(id+285), md5(id+286), md5(id+287), md5(id+288), md5(id+289), md5(id+290), md5(id+291), md5(id+292), md5(id+293), md5(id+294), md5(id+295), md5(id+296), md5(id+297), md5(id+298), md5(id+299)), concat(md5(id+300), md5(id+301), md5(id+302), md5(id+303), md5(id+304), md5(id+305), md5(id+306), md5(id+307), md5(id+308), md5(id+309), md5(id+310), md5(id+311), md5(id+312), md5(id+313), md5(id+314), md5(id+315), md5(id+316), md5(id+317), md5(id+318), md5(id+319)), concat(md5(id+320), md5(id+321), md5(id+322), md5(id+323), md5(id+324), md5(id+325), md5(id+326), md5(id+327), md5(id+328), md5(id+329), md5(id+330), md5(id+331), md5(id+332), md5(id+333), md5(id+334), md5(id+335), md5(id+336), md5(id+337), md5(id+338), md5(id+339)), concat(md5(id+340), md5(id+341), md5(id+342), md5(id+343), md5(id+344), md5(id+345), md5(id+346), md5(id+347), md5(id+348), md5(id+349), md5(id+350), md5(id+351), md5(id+352), md5(id+353), md5(id+354), md5(id+355), md5(id+356), md5(id+357), md5(id+358), md5(id+359))), concat(concat(md5(id+360), md5(id+361), md5(id+362), md5(id+363), md5(id+364), md5(id+365), md5(id+366), md5(id+367), md5(id+368), md5(id+369), md5(id+370), md5(id+371), md5(id+372), md5(id+373), md5(id+374), md5(id+375), md5(id+376), md5(id+377), md5(id+378), md5(id+379)), concat(md5(id+380), md5(id+381), md5(id+382), md5(id+383), md5(id+384), md5(id+385), md5(id+386), md5(id+387), md5(id+388), md5(id+389), md5(id+390), md5(id+391), md5(id+392), md5(id+393), md5(id+394), md5(id+395), md5(id+396), md5(id+397), md5(id+398), md5(id+399)), concat(md5(id+400), md5(id+401), md5(id+402), md5(id+403), md5(id+404), md5(id+405), md5(id+406), md5(id+407), md5(id+408), md5(id+409), md5(id+410), md5(id+411), md5(id+412), md5(id+413), md5(id+414), md5(id+415), md5(id+416), md5(id+417), md5(id+418), md5(id+419)), concat(md5(id+420), md5(id+421), md5(id+422), md5(id+423), md5(id+424), md5(id+425), md5(id+426), md5(id+427), md5(id+428), md5(id+429), md5(id+430), md5(id+431), md5(id+432), md5(id+433), md5(id+434), md5(id+435), md5(id+436), md5(id+437), md5(id+438), md5(id+439)), concat(md5(id+440), md5(id+441), md5(id+442), md5(id+443), md5(id+444), md5(id+445), md5(id+446), md5(id+447), md5(id+448), md5(id+449), md5(id+450), md5(id+451), md5(id+452), md5(id+453), md5(id+454), md5(id+455), md5(id+456), md5(id+457), md5(id+458), md5(id+459)), concat(md5(id+460), md5(id+461), md5(id+462), md5(id+463), md5(id+464), md5(id+465), md5(id+466), md5(id+467), md5(id+468), md5(id+469), md5(id+470), md5(id+471), md5(id+472), md5(id+473), md5(id+474), md5(id+475), md5(id+476), md5(id+477), md5(id+478), md5(id+479))), concat(concat(md5(id+480), md5(id+481), md5(id+482), md5(id+483), md5(id+484), md5(id+485), md5(id+486), md5(id+487), md5(id+488), md5(id+489), md5(id+490), md5(id+491), md5(id+492), md5(id+493), md5(id+494), md5(id+495), md5(id+496), md5(id+497), md5(id+498), md5(id+499)), concat(md5(id+500), md5(id+501), md5(id+502), md5(id+503), md5(id+504), md5(id+505), md5(id+506), md5(id+507), md5(id+508), md5(id+509), md5(id+510), md5(id+511), md5(id+512), md5(id+513), md5(id+514), md5(id+515), md5(id+516), md5(id+517), md5(id+518), md5(id+519)), concat(md5(id+520), md5(id+521), md5(id+522), md5(id+523), md5(id+524), md5(id+525), md5(id+526), md5(id+527), md5(id+528), md5(id+529), md5(id+530), md5(id+531), md5(id+532), md5(id+533), md5(id+534), md5(id+535), md5(id+536), md5(id+537), md5(id+538), md5(id+539)), concat(md5(id+540), md5(id+541), md5(id+542), md5(id+543), md5(id+544), md5(id+545), md5(id+546), md5(id+547), md5(id+548), md5(id+549), md5(id+550), md5(id+551), md5(id+552), md5(id+553), md5(id+554), md5(id+555), md5(id+556), md5(id+557), md5(id+558), md5(id+559)), concat(md5(id+560), md5(id+561), md5(id+562), md5(id+563), md5(id+564), md5(id+565), md5(id+566), md5(id+567), md5(id+568), md5(id+569), md5(id+570), md5(id+571), md5(id+572), md5(id+573), md5(id+574), md5(id+575), md5(id+576), md5(id+577), md5(id+578), md5(id+579)), concat(md5(id+580), md5(id+581), md5(id+582), md5(id+583), md5(id+584), md5(id+585), md5(id+586), md5(id+587), md5(id+588), md5(id+589), md5(id+590), md5(id+591), md5(id+592), md5(id+593), md5(id+594), md5(id+595), md5(id+596), md5(id+597), md5(id+598), md5(id+599)))), 1, 32 * (1 + mod(id, 600))) from t_ord where id <= 800;

create table t_res (k int auto_increment primary key, a int, b int);

evaluate 'Case 1: INSERT SELECT from an ordered view scans the list in parallel in its order';
set trace on;
insert into t_res (a, b) select x.a, x.c from (select /*+ NO_MERGE */ a, id, c, b from t_ord order by a, id) x;
show trace;
set trace off;
select count(*), sum(cast(k as bigint) * a) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.c from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, c, b from t_ord order by a, id) x;
select count(*), sum(cast(k as bigint) * a) from t_res;

evaluate 'Case 2: row_number() over () over an ordered view scans the list in parallel in its order';
set trace on;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE */ row_number() over () rn, x.a from (select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) x) y;
show trace;
set trace off;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ row_number() over () rn, x.a from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) x) y;

evaluate 'Case 3: ROWNUM over a view that forwards an ordered view - the forwarding view scans the list in parallel in its order';
set trace on;
select count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE */ rownum rn, m.a from (select /*+ NO_MERGE */ x.a, x.id, x.b from (select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) x where length(x.b) > 0) m) y;
show trace;
set trace off;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(rn as bigint) * a) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ rownum rn, m.a from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id, x.b from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) x where length(x.b) > 0) m) y;

evaluate 'Case 4: INSERT SELECT that drives a hash join with an ordered view scans the list in parallel in its order';
truncate table t_res;
set trace on;
insert into t_res (a, b) select /*+ ORDERED USE_HASH(t_key) */ x.a, t_key.d from (select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) x, t_key where x.id = t_key.id;
show trace;
set trace off;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ ORDERED USE_HASH(t_key) NO_PARALLEL_SCAN PARALLEL(1) */ x.a, t_key.d from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) x, t_key where x.id = t_key.id;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;

evaluate 'Case 5: INSERT SELECT that drives a nested loop join with an ordered view scans the list in parallel in its order';
truncate table t_res;
set trace on;
insert into t_res (a, b) select /*+ ORDERED USE_NL(t_key) */ x.a, t_key.d from (select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) x, t_key where x.id = t_key.id;
show trace;
set trace off;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ ORDERED USE_NL(t_key) NO_PARALLEL_SCAN */ x.a, t_key.d from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) x, t_key where x.id = t_key.id;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;

evaluate 'Case 6: INSERT SELECT from an ordered view of rows wider than a page keeps the order across the ranges';
truncate table t_res;
set trace on;
insert into t_res (a, b) select x.a, length(x.w) from (select /*+ NO_MERGE */ a, id, w from t_wide order by a, id) x;
show trace;
set trace off;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, length(x.w) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, w from t_wide order by a, id) x;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;

-- the list is sorted on a, so only the first pages of the list hold rows with a below 3000
evaluate 'Case 7: a filter that only the rows of the first range pass keeps the order when the other ranges give no rows';
truncate table t_res;
insert into t_res (a, b) select y.a, y.id from (select /*+ NO_MERGE */ x.a, x.id from (select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) x where x.a < 3000) y;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ NO_PARALLEL_SCAN */ y.a, y.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ x.a, x.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) x where x.a < 3000) y;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;

evaluate 'Case 8: a small ordered list read with more workers than it has sectors keeps the order';
truncate table t_res;
insert into t_res (a, b) select /*+ PARALLEL(16) */ x.a, x.id from (select /*+ NO_MERGE */ a, id, b from t_ord where id <= 3000 order by a, id) x;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ NO_PARALLEL_SCAN */ x.a, x.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord where id <= 3000 order by a, id) x;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;

evaluate 'Case 9: INSERT SELECT through a view of UNION ALL whose second operand is a parallel heap scan keeps the order of the operands';
truncate table t_res;
set trace on;
insert into t_res (a, b) select v.a, v.id from (select /*+ NO_MERGE */ u.a, u.id, u.b from ((select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) union all (select /*+ NO_MERGE */ -id, a, b from t_ord where c < 4)) u) v;
show trace;
set trace off;
select count(*), sum(case when a >= 0 then cast(k as bigint) * a end), max(case when a >= 0 then k end), min(case when a < 0 then k end), sum(case when a < 0 then cast(a as bigint) end) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ NO_PARALLEL_SCAN */ v.a, v.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ u.a, u.id, u.b from ((select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) union all (select /*+ NO_MERGE NO_PARALLEL_SCAN */ -id, a, b from t_ord where c < 4)) u) v;
select count(*), sum(case when a >= 0 then cast(k as bigint) * a end), max(case when a >= 0 then k end), min(case when a < 0 then k end), sum(case when a < 0 then cast(a as bigint) end) from t_res;

evaluate 'Case 10: INSERT SELECT through a view of UNION ALL whose second operand has a few rows keeps the order of the operands';
truncate table t_res;
insert into t_res (a, b) select v.a, v.id from (select /*+ NO_MERGE */ u.a, u.id, u.b from ((select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) union all (select /*+ NO_MERGE */ id, a, b from t_ord where id <= 5)) u) v;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ NO_PARALLEL_SCAN */ v.a, v.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ u.a, u.id, u.b from ((select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) union all (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, a, b from t_ord where id <= 5)) u) v;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;

-- the index scan of the second operand gives a list that starts in memory, so UNION ALL copies its rows into the list
-- of the first operand, after the lists that the parallel sort connected to it
evaluate 'Case 11: a view of UNION ALL whose rows were copied after connected lists reads the list of UNION ALL serially in its order';
truncate table t_res;
set trace on;
insert into t_res (a, b) select v.a, v.id from (select /*+ NO_MERGE */ u.a, u.id, u.b from ((select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) union all (select /*+ NO_MERGE */ id, a, b from t_ord where id <= 2000)) u) v;
show trace;
set trace off;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ NO_PARALLEL_SCAN */ v.a, v.id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ u.a, u.id, u.b from ((select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) union all (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, a, b from t_ord where id <= 2000)) u) v;
select count(*), sum(cast(k as bigint) * a), sum(cast(k as bigint) * b) from t_res;

-- pid is id / 2, so each row has up to two children; the WHERE clause keeps the first 10000 rows that the hierarchy visits
evaluate 'Case 12: a session variable in the WHERE clause of a hierarchical query over a forwarding view follows the order of the view';
set @v = 0;
set trace on;
select count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE */ id from (select /*+ NO_MERGE */ id, pid, b from (select /*+ NO_MERGE */ id, pid, b from t_ord order by c, id) x) d where (@v := @v + 1) <= 10000 start with pid = 0 connect by prior id = pid) h;
show trace;
set trace off;
set @v = 0;
select /*+ NO_PARALLEL_SCAN */ count(*), sum(cast(id as bigint)) from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ id, pid, b from t_ord order by c, id) x) d where (@v := @v + 1) <= 10000 start with pid = 0 connect by prior id = pid) h;

drop variable @v;

-- a build of 20000 rows exceeds 64k, so the hash join spills its partitions; the trace shows the parallel scan of
-- the ordered view with gather: mergeable list
evaluate 'Case 13: INSERT SELECT that drives a hash join whose build spilled scans the list in parallel without keeping its order';
set system parameters 'max_hash_list_scan_size=64k';
truncate table t_res;
set trace on;
insert into t_res (a, b) select /*+ ORDERED USE_HASH(t_key) */ x.a, t_key.d from (select /*+ NO_MERGE */ a, id, b from t_ord order by a, id) x, t_key where x.id = t_key.id;
show trace;
set trace off;
select count(*), sum(cast(a as bigint)), sum(cast(b as bigint)), sum(cast(a as bigint) * b) from t_res;
truncate table t_res;
insert into t_res (a, b) select /*+ ORDERED USE_HASH(t_key) NO_PARALLEL_SCAN PARALLEL(1) */ x.a, t_key.d from (select /*+ NO_MERGE NO_PARALLEL_SCAN */ a, id, b from t_ord order by a, id) x, t_key where x.id = t_key.id;
select count(*), sum(cast(a as bigint)), sum(cast(b as bigint)), sum(cast(a as bigint) * b) from t_res;
set system parameters 'max_hash_list_scan_size=default';

drop table t_ord, t_key, t_wide, t_res;
