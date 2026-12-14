/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  FORMAT over NUMERIC values of up to 38 digits and over Float NUMERIC values of 39 or more integer digits
 *  FORMAT groups the integer digits and prints the given number of decimals. A Fixed NUMERIC holds up to 38
 *  digits, while a Float NUMERIC holds 40 significant digits and up to 254 integer digits.
 *  Known wrong result: on 11.5.0.3407 FORMAT prints a string of # instead of the digits for a value of 39
 *  or more integer digits, without an error, as it does for a DOUBLE of that size. The spec does not list
 *  FORMAT among the changed functions, and the developer has been asked whether this is intended. Case 3
 *  and Case 4 keep this output until then.
 *
 *  Coverage:
 *    Case 1:  FORMAT of Fixed NUMERIC values of up to 38 digits groups every integer digit
 *    Case 2:  FORMAT of Float NUMERIC values of up to 38 integer digits, with decimals and with a small value
 *    Case 3:  FORMAT of a 40-digit Float NUMERIC - known wrong result, prints # instead of the digits
 *    Case 4:  FORMAT of a 39-digit integer and of a Float NUMERIC of 50 integer digits - known wrong result, prints #
 */

evaluate 'Case 1: FORMAT of Fixed NUMERIC values of up to 38 digits groups every integer digit';
SELECT FORMAT(CAST(99999999999999999999999999999999999999 AS NUMERIC(38,0)), 0) AS f38;
SELECT FORMAT(CAST(1234567890123456789012345678901234567.8 AS NUMERIC(38,1)), 1) AS f38_1;
SELECT FORMAT(CAST(-12345.678 AS NUMERIC(10,3)), 2) AS f_neg;

evaluate 'Case 2: FORMAT of Float NUMERIC values of up to 38 integer digits, with decimals and with a small value';
SELECT FORMAT(12345678901234567890, 2) AS f20, FORMAT(123456789012345678901234567890, 2) AS f30;
SELECT FORMAT(CAST(12345678901234567890123456789012345678 AS NUMERIC), 0) AS f38_float;
SELECT FORMAT(1.5, 10) AS f_dec, FORMAT(0.000000000000000000000000000001, 30) AS f_small;

evaluate 'Case 3: FORMAT of a 40-digit Float NUMERIC - known wrong result, prints # instead of the digits';
SELECT FORMAT(1234567890123456789012345678901234567890, 0) AS f40_literal;
SELECT FORMAT(CAST(1234567890123456789012345678901234567890 AS NUMERIC), 2) AS f40_cast;

evaluate 'Case 4: FORMAT of a 39-digit integer and of a Float NUMERIC of 50 integer digits - known wrong result, prints #';
SELECT FORMAT(123456789012345678901234567890123456789, 0) AS f39;
SELECT FORMAT(12345678901234567890123456789012345678900000000000, 0) AS f50;
