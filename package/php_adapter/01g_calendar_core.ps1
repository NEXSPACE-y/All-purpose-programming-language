# Phase 3 Batch 3-7: ext/calendar runtime core (C# 5.0 zero-dependency implementation)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock.

$script:ALLPhpCalendarCsCode = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace AllPhp.CalendarRuntime
{
    public sealed class CalDateResult
    {
        public long Year;
        public long Month;
        public long Day;
        public long Dow;
        public bool HasDow;
        public string DateText;
        public string AbbrevDayName;
        public string DayName;
        public string AbbrevMonth;
        public string MonthName;
        public string ErrorMessage;
        public byte[] HebrewBytes;
    }

    public static class PhpCalendarOps
    {
        public const int CAL_GREGORIAN = 0;
        public const int CAL_JULIAN = 1;
        public const int CAL_JEWISH = 2;
        public const int CAL_FRENCH = 3;
        public const int CAL_NUM_CALS = 4;

        public const int CAL_DOW_DAYNO = 0;
        public const int CAL_DOW_LONG = 1;
        public const int CAL_DOW_SHORT = 2;

        public const int CAL_MONTH_GREGORIAN_SHORT = 0;
        public const int CAL_MONTH_GREGORIAN_LONG = 1;
        public const int CAL_MONTH_JULIAN_SHORT = 2;
        public const int CAL_MONTH_JULIAN_LONG = 3;
        public const int CAL_MONTH_JEWISH = 4;
        public const int CAL_MONTH_FRENCH = 5;

        public const int CAL_EASTER_DEFAULT = 0;
        public const int CAL_EASTER_ROMAN = 1;
        public const int CAL_EASTER_ALWAYS_GREGORIAN = 2;
        public const int CAL_EASTER_ALWAYS_JULIAN = 3;

        public const int CAL_JEWISH_ADD_ALAFIM_GERESH = 2;
        public const int CAL_JEWISH_ADD_ALAFIM = 4;
        public const int CAL_JEWISH_ADD_GERESHAYIM = 8;

        private const long CAL_INT32_MAX = 2147483647L;
        private const long CAL_INT32_MIN = -2147483648L;
        private const long CAL_MAX_ARG = 2147483646L;
        private const long CAL_MIN_YEAR = -2147483647L;

        private const long JEWISH_SDN_OFFSET = 347997L;
        private const long HALAKIM_PER_HOUR = 1080L;
        private const long HALAKIM_PER_DAY = 25920L;
        private const long HALAKIM_PER_LUNAR_CYCLE = 29L * HALAKIM_PER_DAY + 13753L;
        private const long HALAKIM_PER_METONIC_CYCLE = 235L * HALAKIM_PER_LUNAR_CYCLE;

        private static readonly string[] DayNameShort = new string[] { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" };
        private static readonly string[] DayNameLong = new string[] { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" };

        private static readonly string[] MonthGregShort = new string[] { "", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
        private static readonly string[] MonthGregLong = new string[] { "", "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" };

        private static readonly string[] MonthJewishLeap = new string[] { "", "Tishri", "Heshvan", "Kislev", "Tevet", "Shevat", "Adar I", "Adar II", "Nisan", "Iyyar", "Sivan", "Tammuz", "Av", "Elul" };
        private static readonly string[] MonthJewishNonLeap = new string[] { "", "Tishri", "Heshvan", "Kislev", "Tevet", "Shevat", "Adar", "Adar", "Nisan", "Iyyar", "Sivan", "Tammuz", "Av", "Elul" };

        private static readonly string[] MonthFrench = new string[] { "", "Vendemiaire", "Brumaire", "Frimaire", "Nivose", "Pluviose", "Ventose", "Germinal", "Floreal", "Prairial", "Messidor", "Thermidor", "Fructidor", "Extra" };

        private static readonly byte[][] HebrewMonthsLeap = new byte[][] {
            new byte[0],
            new byte[] { 0xFA, 0xF9, 0xF8, 0xE9 }, // Tishri
            new byte[] { 0xE7, 0xF9, 0xE5, 0xEF }, // Heshvan
            new byte[] { 0xEB, 0xF1, 0xEC, 0xE5 }, // Kislev
            new byte[] { 0xE8, 0xE1, 0xFA },       // Tevet
            new byte[] { 0xF9, 0xE1, 0xE8 },       // Shevat
            new byte[] { 0xE0, 0xE3, 0xF8, 0x20, 0xE0, 0x27 }, // Adar I
            new byte[] { 0xE0, 0xE3, 0xF8, 0x20, 0xE1, 0x27 }, // Adar II
            new byte[] { 0xF0, 0xE9, 0xF1, 0xEF }, // Nisan
            new byte[] { 0xE0, 0xE9, 0xE9, 0xF8 }, // Iyyar
            new byte[] { 0xF1, 0xE9, 0xE5, 0xEF }, // Sivan
            new byte[] { 0xFA, 0xEE, 0xE5, 0xE6 }, // Tammuz
            new byte[] { 0xE0, 0xE1 },             // Av
            new byte[] { 0xE0, 0xEC, 0xE5, 0xEC }  // Elul
        };

        private static readonly byte[] HebrewAdarNonLeap = new byte[] { 0xE0, 0xE3, 0xF8 };
        private static readonly byte[] HebrewAlafimWord = new byte[] { 0xE0, 0xEC, 0xF4, 0xE9, 0xED };

        public static long GregorianToJd(long month, long day, long year)
        {
            if (year == 0 || month <= 0 || month > 12 || day <= 0 || day > 31) return 0L;
            int y32 = unchecked((int)year);
            int ryear = (y32 < 0) ? (y32 + 4801) : (y32 + 4800);
            if (ryear <= 0) return 0L;

            long ryear64 = (long)ryear;
            long rmonth = month;
            if (rmonth > 2)
            {
                rmonth -= 3;
            }
            else
            {
                rmonth += 9;
                ryear64 -= 1;
            }
            long c = ryear64 / 100L;
            long ya = ryear64 - 100L * c;
            long sdn = ((146097L * c) / 4L) + ((1461L * ya) / 4L) + ((153L * rmonth + 2L) / 5L) + day - 32045L;
            return (sdn < 1L) ? 0L : sdn;
        }

        public static void JdToGregorian(long sdn, out long year, out long month, out long day)
        {
            year = 0; month = 0; day = 0;
            if (sdn <= 0) return;

            // Match PHP SdnToGregorian arithmetic and avoid 64-bit / 32-bit overflow bounds (gh16834)
            if (sdn > 784350000000L) return;

            long temp = (sdn + 32045L) * 4L - 1L;
            long century = temp / 146097L;
            temp = ((temp % 146097L) / 4L) * 4L + 3L;
            long ryear = century * 100L + (temp / 1461L);
            if (ryear > CAL_INT32_MAX || ryear <= 0) return;

            long rday = ((temp % 1461L) / 4L) * 5L + 2L;
            long rmonth = rday / 153L;
            rday = ((rday % 153L) / 5L) + 1L;

            if (rmonth < 10)
            {
                rmonth += 3;
            }
            else
            {
                rmonth -= 9;
                ryear += 1;
            }
            ryear -= 4800L;
            if (ryear <= 0) ryear -= 1;

            year = ryear;
            month = rmonth;
            day = rday;
        }

        public static long JulianToJd(long month, long day, long year)
        {
            if (year == 0 || month <= 0 || month > 12 || day <= 0 || day > 31) return 0L;
            int y32 = unchecked((int)year);
            int ryear = (y32 < 0) ? (y32 + 4801) : (y32 + 4800);
            if (ryear <= 0) return 0L;

            long ryear64 = (long)ryear;
            long rmonth = month;
            if (rmonth > 2)
            {
                rmonth -= 3;
            }
            else
            {
                rmonth += 9;
                ryear64 -= 1;
            }
            return ((1461L * ryear64) / 4L) + ((153L * rmonth + 2L) / 5L) + day - 32083L;
        }

        public static void JdToJulian(long sdn, out long year, out long month, out long day)
        {
            year = 0; month = 0; day = 0;
            if (sdn <= 0 || sdn > 536838828L) return;

            long temp = (sdn + 32083L) * 4L - 1L;
            long ryear = temp / 1461L;
            if (ryear <= 0 || ryear > CAL_INT32_MAX) return;

            long rday = ((temp % 1461L) / 4L) * 5L + 2L;
            long rmonth = rday / 153L;
            rday = ((rday % 153L) / 5L) + 1L;

            if (rmonth < 10)
            {
                rmonth += 3;
            }
            else
            {
                rmonth -= 9;
                ryear += 1;
            }
            ryear -= 4800L;
            if (ryear <= 0) ryear -= 1;

            year = ryear;
            month = rmonth;
            day = rday;
        }

        public static long FrenchToJd(long month, long day, long year)
        {
            if (year < 1 || year > 14 || month < 1 || month > 13 || day < 1 || day > 30) return 0L;
            return ((1461L * year) / 4L) - 365L + (month - 1L) * 30L + day + 2375839L;
        }

        public static void JdToFrench(long sdn, out long year, out long month, out long day)
        {
            year = 0; month = 0; day = 0;
            if (sdn < 2375840L || sdn > 2380952L) return;

            long temp = (sdn - 2375474L) * 4L - 1L;
            long y = temp / 1461L;
            long d = ((temp % 1461L) / 4L) + 1L;
            long m = (d - 1L) / 30L + 1L;
            d = ((d - 1L) % 30L) + 1L;

            year = y;
            month = m;
            day = d;
        }

        private static bool IsJewishLeapYear(long year)
        {
            long rem = ((7L * year + 1L) % 19L);
            if (rem < 0) rem += 19L;
            return rem < 7L;
        }

        private static void MoladOfMetonicCycle(long cycle, out long sdnDay, out long remHalakim)
        {
            // Molad of BaHaRaD is day 2, 5h, 204p before day count of epoch; relative to SDN 347997 (Wait: PHP jewish.c exact formula)
            // In jewish.c: total halakim from BaHaRaD (epoch day 347997? Wait: year 1 Tishri 1 = SDN 347998!)
            // Start with 2d 5h 204p = 2*25920 + 5*1080 + 204 = 57444? No, Sunday=0 -> Monday=1 (day 2 in Sun=1..7).
            // Actually exact value matches: 1d 5h 204p past Sunday midnight -> 31524 halakim past day 0 (= SDN 347997)
            long total = 31524L + cycle * HALAKIM_PER_METONIC_CYCLE;
            // Notice Wait: check cycle*HALAKIM_PER_METONIC_CYCLE doesn't overflow for years up to ~900000:
            // cycle <= 50000 -> total <= 50000 * 235 * 765433 ~ 9e12 (fits easily in Int64 = 9.22e18!)
            sdnDay = total / HALAKIM_PER_DAY;
            remHalakim = total % HALAKIM_PER_DAY;
        }

        private static long FindStartOfJewishYear(long year)
        {
            long cycle = (year - 1L) / 19L;
            long cycleYear = (year - 1L) % 19L;

            long sdn;
            long halakim;
            MoladOfMetonicCycle(cycle, out sdn, out halakim);

            long months = 12L * cycleYear + ((7L * cycleYear + 1L) / 19L);
            long addHalakim = months * HALAKIM_PER_LUNAR_CYCLE + halakim;
            sdn += addHalakim / HALAKIM_PER_DAY;
            halakim = addHalakim % HALAKIM_PER_DAY;

            // Tishri 1 postponement (Dehiyot)
            // Day of week: 0=Sun, 1=Mon, 2=Tue, 3=Wed, 4=Thu, 5=Fri, 6=Sat
            // Note: SDN 347998 is Mon -> 347998 + 1? Let's use ((sdn + 1) % 7) where sdn=1 corresponds to Monday:
            // Let's check: SDN 347998 (Tishri 1 of year 1) + 1 = 347999 -> % 7: 347999 = 49714 * 7 + 1 (Monday = 1)!
            long dow = (sdn + 1L) % 7L;
            //Wait check cycle=0, year=1: total=31524 -> sdn=1, halakim=5604 (5h 204p). Wait 347997 + 1 = 347998. (347998 + 1) % 7 = 1 (Mon).
            // So when sdn is relative days from 347997: dow = (sdn + 1) % 7?
            // Let's check: sdn=1 -> (1 + 1)%7 = 2?! Wait 347997 % 7 = 6 (Sun)! So (347997 + sdn + 1) % 7 = (sdn + 0) % 7!
            // Let's verify year 1: sdn=1, 347997 + 1 = 347998. In PHP: JDDayOfWeek(347998) = (347998 % 7 + 1) % 7 = (0 + 1) % 7 = 1 (Monday)!
            // Let's verify 5763: we have exact oracle JD for 1/15/5763 = 2452539 => 1/1/5763 = 2452525!
            dow = (sdn + JEWISH_SDN_OFFSET + 1L) % 7L;

            bool isLeap = IsJewishLeapYear(year);
            bool prevLeap = (year > 1L) ? IsJewishLeapYear(year - 1L) : false;

            // 1. Lo ADU Rosh (Sun=0, Wed=3, Fri=5)
            // 2. Molad Zaken (>= 18h = 19440p)
            // 3. GaTRaD (non-leap, Tue=2, >= 9h 204p = 9924p)
            // 4. BeTU'TeKaPoT (prev year leap, Mon=1, >= 15h 589p = 16789p)
            bool postpone = false;
            if (halakim >= 18L * HALAKIM_PER_HOUR)
            {
                postpone = true;
            }
            else if (dow == 2L && halakim >= (9L * HALAKIM_PER_HOUR + 204L) && !isLeap)
            {
                postpone = true;
            }
            else if (dow == 1L && halakim >= (15L * HALAKIM_PER_HOUR + 589L) && prevLeap)
            {
                postpone = true;
            }

            if (postpone)
            {
                sdn += 1L;
                dow = (sdn + JEWISH_SDN_OFFSET + 1L) % 7L;
            }
            if (dow == 0L || dow == 3L || dow == 5L)
            {
                sdn += 1L;
            }
            return sdn + JEWISH_SDN_OFFSET;
        }

        public static long JewishToJd(long month, long day, long year)
        {
            if (year < CAL_INT32_MIN || year > CAL_INT32_MAX)
            {
                return -1L; // sentinel for ValueError in caller
            }
            if (year <= 0 || month <= 0 || month > 13 || day <= 0 || day > 30) return 0L;

            long tishri1 = FindStartOfJewishYear(year);
            long nextTishri1 = FindStartOfJewishYear(year + 1L);
            long yearLength = nextTishri1 - tishri1;
            int heshvanDays = (yearLength == 355L || yearLength == 385L) ? 30 : 29;
            int kislevDays = (yearLength == 353L || yearLength == 383L) ? 29 : 30;
            bool isLeap = IsJewishLeapYear(year);

            // Months 1..5: Tishri(30), Heshvan(29/30), Kislev(29/30), Tevet(29), Shevat(30)
            // Months 6..7: Leap -> Adar I(30), Adar II(29); Non-leap -> both map to Adar(29) starting right after Shevat!
            // Months 8..13: Nisan(30), Iyyar(29), Sivan(30), Tammuz(29), Av(30), Elul(29)
            long offset = 0;
            switch (month)
            {
                case 1: offset = 0; break;
                case 2: offset = 30; break;
                case 3: offset = 30 + heshvanDays; break;
                case 4: offset = 30 + heshvanDays + kislevDays; break;
                case 5: offset = 30 + heshvanDays + kislevDays + 29; break;
                case 6:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30;
                    break;
                case 7:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30 + (isLeap ? 30 : 0);
                    break;
                case 8:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30 + (isLeap ? 59 : 29);
                    break;
                case 9:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30 + (isLeap ? 59 : 29) + 30;
                    break;
                case 10:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30 + (isLeap ? 59 : 29) + 30 + 29;
                    break;
                case 11:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30 + (isLeap ? 59 : 29) + 30 + 29 + 30;
                    break;
                case 12:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30 + (isLeap ? 59 : 29) + 30 + 29 + 30 + 29;
                    break;
                case 13:
                    offset = 30 + heshvanDays + kislevDays + 29 + 30 + (isLeap ? 59 : 29) + 30 + 29 + 30 + 29 + 30;
                    break;
            }
            return tishri1 + offset + (day - 1L);
        }

        public static void JdToJewish(long sdn, out long year, out long month, out long day)
        {
            year = 0; month = 0; day = 0;
            if (sdn <= JEWISH_SDN_OFFSET || sdn > 324542846L) return;

            // Approximate year using average year length 365.246822206 days (use integer 64-bit math)
            long approxYear = ((sdn - JEWISH_SDN_OFFSET) * 10000L) / 3652468L + 1L;
            if (approxYear < 1L) approxYear = 1L;

            long tishri1 = FindStartOfJewishYear(approxYear);
            while (tishri1 > sdn)
            {
                approxYear -= 1L;
                tishri1 = FindStartOfJewishYear(approxYear);
            }
            long nextTishri1 = FindStartOfJewishYear(approxYear + 1L);
            while (sdn >= nextTishri1)
            {
                approxYear += 1L;
                tishri1 = nextTishri1;
                nextTishri1 = FindStartOfJewishYear(approxYear + 1L);
            }

            long dayInYear = sdn - tishri1; // 0-based
            long yearLength = nextTishri1 - tishri1;
            int heshvanDays = (yearLength == 355L || yearLength == 385L) ? 30 : 29;
            int kislevDays = (yearLength == 353L || yearLength == 383L) ? 29 : 30;
            bool isLeap = IsJewishLeapYear(approxYear);

            int[] monthLens = new int[] {
                0,
                30, heshvanDays, kislevDays, 29, 30,
                isLeap ? 30 : 0, 29,
                30, 29, 30, 29, 30, 29
            };

            long rem = dayInYear;
            for (int m = 1; m <= 13; m++)
            {
                int ml = monthLens[m];
                if (ml == 0) continue;
                if (rem < ml)
                {
                    year = approxYear;
                    month = m;
                    day = rem + 1L;
                    return;
                }
                rem -= ml;
            }
        }

        private static void AppendHebrewNumber(List<byte> buf, long num, bool addGereshayim)
        {
            if (num <= 0) return;
            List<byte> letters = new List<byte>();

            while (num >= 400L)
            {
                letters.Add(0xFA); // Tav
                num -= 400L;
            }
            if (num >= 100L)
            {
                long h = num / 100L;
                if (h == 1L) letters.Add(0xF7);
                else if (h == 2L) letters.Add(0xF8);
                else if (h == 3L) letters.Add(0xF9);
                num %= 100L;
            }

            if (num == 15L)
            {
                letters.Add(0xE8); // Tet
                letters.Add(0xE5); // Vav
                num = 0;
            }
            else if (num == 16L)
            {
                letters.Add(0xE8); // Tet
                letters.Add(0xE6); // Zayin
                num = 0;
            }
            else
            {
                if (num >= 10L)
                {
                    switch (num / 10L)
                    {
                        case 1: letters.Add(0xE9); break;
                        case 2: letters.Add(0xEB); break;
                        case 3: letters.Add(0xEC); break;
                        case 4: letters.Add(0xEE); break;
                        case 5: letters.Add(0xF0); break;
                        case 6: letters.Add(0xF1); break;
                        case 7: letters.Add(0xF2); break;
                        case 8: letters.Add(0xF4); break;
                        case 9: letters.Add(0xF6); break;
                    }
                    num %= 10L;
                }
                if (num > 0L)
                {
                    letters.Add((byte)(0xDF + num)); // 1->0xE0 .. 9->0xE8
                }
            }

            if (letters.Count == 0) return;
            if (!addGereshayim)
            {
                buf.AddRange(letters);
            }
            else if (letters.Count == 1)
            {
                buf.Add(letters[0]);
                buf.Add((byte)'\'');
            }
            else
            {
                for (int i = 0; i < letters.Count - 1; i++) buf.Add(letters[i]);
                buf.Add((byte)'"');
                buf.Add(letters[letters.Count - 1]);
            }
        }

        public static CalDateResult FormatJdToJewish(long jd, bool hebrew, long flags)
        {
            CalDateResult r = new CalDateResult();
            long y, m, d;
            JdToJewish(jd, out y, out m, out d);
            r.Year = y; r.Month = m; r.Day = d;
            if (!hebrew)
            {
                r.DateText = m.ToString(CultureInfo.InvariantCulture) + "/" + d.ToString(CultureInfo.InvariantCulture) + "/" + y.ToString(CultureInfo.InvariantCulture);
                r.HebrewBytes = Encoding.ASCII.GetBytes(r.DateText);
                return r;
            }
            if (y == 0)
            {
                r.HebrewBytes = new byte[0];
                return r;
            }
            if (y > 9999L)
            {
                r.ErrorMessage = "Year out of range (0-9999)";
                return r;
            }

            bool addGereshayim = (flags & CAL_JEWISH_ADD_GERESHAYIM) != 0;
            bool addAlafimGeresh = (flags & CAL_JEWISH_ADD_ALAFIM_GERESH) != 0;
            bool addAlafim = (flags & CAL_JEWISH_ADD_ALAFIM) != 0;

            List<byte> buf = new List<byte>();
            // Day
            AppendHebrewNumber(buf, d, addGereshayim);
            buf.Add((byte)' ');

            // Month
            if (m == 6L && !IsJewishLeapYear(y))
            {
                buf.AddRange(HebrewAdarNonLeap);
            }
            else if (m == 7L && !IsJewishLeapYear(y))
            {
                buf.AddRange(HebrewAdarNonLeap);
            }
            else if (m >= 1 && m <= 13)
            {
                buf.AddRange(HebrewMonthsLeap[m]);
            }
            buf.Add((byte)' ');

            // Year
            long thousands = y / 1000L;
            long remYear = y % 1000L;
            if (thousands > 0L)
            {
                buf.Add((byte)(0xDF + thousands)); // 1..9 -> 0xE0..0xE8
                if (addAlafimGeresh) buf.Add((byte)'\'');
                if (addAlafim)
                {
                    buf.Add((byte)' ');
                    buf.AddRange(HebrewAlafimWord);
                    buf.Add((byte)' ');
                }
            }
            if (remYear > 0L)
            {
                AppendHebrewNumber(buf, remYear, addGereshayim);
            }

            r.HebrewBytes = buf.ToArray();
            return r;
        }

        public static long JdDayOfWeekNum(long jd)
        {
            // PHP C: day = (julian_day % 7) + 1; if (day < 0) day += 7? Actually in 64-bit:
            // Check oracle: jd=0 -> Mon(1), jd=1 -> Tue(2), jd=2451545 -> Sat(6)
            // (jd + 1) % 7 with positive modulo:
            long rem = (jd + 1L) % 7L;
            if (rem < 0) rem += 7L;
            return rem;
        }

        public static string JdDayOfWeekModeString(long jd, long mode)
        {
            long dow = JdDayOfWeekNum(jd);
            if (mode == CAL_DOW_LONG) return DayNameLong[dow];
            if (mode == CAL_DOW_SHORT) return DayNameShort[dow];
            return dow.ToString(CultureInfo.InvariantCulture);
        }

        public static string JdMonthName(long jd, long mode)
        {
            long y, m, d;
            switch (mode)
            {
                case CAL_MONTH_GREGORIAN_LONG:
                    JdToGregorian(jd, out y, out m, out d);
                    return (m >= 1 && m <= 12) ? MonthGregLong[m] : "";
                case CAL_MONTH_JULIAN_SHORT:
                    JdToJulian(jd, out y, out m, out d);
                    return (m >= 1 && m <= 12) ? MonthGregShort[m] : "";
                case CAL_MONTH_JULIAN_LONG:
                    JdToJulian(jd, out y, out m, out d);
                    return (m >= 1 && m <= 12) ? MonthGregLong[m] : "";
                case CAL_MONTH_JEWISH:
                    JdToJewish(jd, out y, out m, out d);
                    if (m < 1 || m > 13 || y == 0) return "";
                    return IsJewishLeapYear(y) ? MonthJewishLeap[m] : MonthJewishNonLeap[m];
                case CAL_MONTH_FRENCH:
                    JdToFrench(jd, out y, out m, out d);
                    return (m >= 1 && m <= 13) ? MonthFrench[m] : "";
                case CAL_MONTH_GREGORIAN_SHORT:
                default:
                    JdToGregorian(jd, out y, out m, out d);
                    return (m >= 1 && m <= 12) ? MonthGregShort[m] : "";
            }
        }

        public static long CalDaysInMonth(long calendar, long month, long year, out string errorMsg)
        {
            errorMsg = null;
            if (calendar < 0 || calendar >= CAL_NUM_CALS)
            {
                errorMsg = "cal_days_in_month(): Argument #1 ($calendar) must be a valid calendar ID";
                return -1;
            }
            if (month < 1 || month > CAL_MAX_ARG)
            {
                errorMsg = "cal_days_in_month(): Argument #2 ($month) must be between 1 and 2147483646";
                return -1;
            }
            if (year < CAL_MIN_YEAR)
            {
                errorMsg = "cal_days_in_month(): Argument #3 ($year) must be greater than or equal to -2147483647";
                return -1;
            }
            if (year > CAL_MAX_ARG)
            {
                errorMsg = "cal_days_in_month(): Argument #3 ($year) must be less than 2147483646";
                return -1;
            }

            // Compute days using consecutive first-of-months via SDN, matching PHP cal_days_in_month logic!
            if (calendar == CAL_GREGORIAN)
            {
                if (month > 12 || year == 0) { errorMsg = "Invalid date"; return -1; }
                long jd1 = GregorianToJd(month, 1, year);
                if (jd1 == 0) { errorMsg = "Invalid date"; return -1; }
                long nextMonth = month + 1;
                long nextYear = year;
                if (nextMonth > 12) { nextMonth = 1; nextYear = (nextYear == -1) ? 1 : (nextYear + 1); }
                long jd2 = GregorianToJd(nextMonth, 1, nextYear);
                return jd2 - jd1;
            }
            if (calendar == CAL_JULIAN)
            {
                if (month > 12 || year == 0) { errorMsg = "Invalid date"; return -1; }
                long jd1 = JulianToJd(month, 1, year);
                if (jd1 == 0) { errorMsg = "Invalid date"; return -1; }
                long nextMonth = month + 1;
                long nextYear = year;
                if (nextMonth > 12) { nextMonth = 1; nextYear = (nextYear == -1) ? 1 : (nextYear + 1); }
                long jd2 = JulianToJd(nextMonth, 1, nextYear);
                return jd2 - jd1;
            }
            if (calendar == CAL_FRENCH)
            {
                if (year < 1 || year > 14 || month > 13) { errorMsg = "Invalid date"; return -1; }
                if (month <= 12) return 30L;
                return (year == 3 || year == 7 || year == 11) ? 6L : 5L;
            }
            if (calendar == CAL_JEWISH)
            {
                if (year < 1 || month > 13) { errorMsg = "Invalid date"; return -1; }
                if (month == 6 && !IsJewishLeapYear(year)) return 0L;
                long jd1 = JewishToJd(month, 1, year);
                long nextMonth = month + 1;
                long nextYear = year;
                if (month == 5 && !IsJewishLeapYear(year)) nextMonth = 7;
                if (nextMonth > 13) { nextMonth = 1; nextYear++; }
                long jd2 = JewishToJd(nextMonth, 1, nextYear);
                return jd2 - jd1;
            }
            errorMsg = "Invalid date";
            return -1;
        }

        public static long CalToJd(long calendar, long month, long day, long year, out string errorMsg)
        {
            errorMsg = null;
            if (calendar < 0 || calendar >= CAL_NUM_CALS)
            {
                errorMsg = "cal_to_jd(): Argument #1 ($calendar) must be a valid calendar ID";
                return -1;
            }
            if (month < 1 || month > CAL_MAX_ARG)
            {
                errorMsg = "cal_to_jd(): Argument #2 ($month) must be between 1 and 2147483646";
                return -1;
            }
            if (day < CAL_INT32_MIN || day > CAL_INT32_MAX)
            {
                errorMsg = "cal_to_jd(): Argument #3 ($day) must be between -2147483648 and 2147483647";
                return -1;
            }
            if (year < CAL_MIN_YEAR)
            {
                errorMsg = "cal_to_jd(): Argument #4 ($year) must be greater than or equal to -2147483647";
                return -1;
            }
            if (year > CAL_MAX_ARG)
            {
                errorMsg = "cal_to_jd(): Argument #4 ($year) must be less than 2147483646";
                return -1;
            }

            switch (calendar)
            {
                case CAL_GREGORIAN: return GregorianToJd(month, day, year);
                case CAL_JULIAN: return JulianToJd(month, day, year);
                case CAL_JEWISH: return JewishToJd(month, day, year);
                case CAL_FRENCH: return FrenchToJd(month, day, year);
                default: return 0L;
            }
        }

        public static CalDateResult CalFromJd(long jd, long calendar)
        {
            CalDateResult r = new CalDateResult();
            if (calendar < 0 || calendar >= CAL_NUM_CALS)
            {
                r.ErrorMessage = "cal_from_jd(): Argument #2 ($calendar) must be a valid calendar ID";
                return r;
            }

            long y = 0, m = 0, d = 0;
            string monShort = "";
            string monLong = "";
            bool hasDow = true;

            switch (calendar)
            {
                case CAL_GREGORIAN:
                    JdToGregorian(jd, out y, out m, out d);
                    if (m >= 1 && m <= 12) { monShort = MonthGregShort[m]; monLong = MonthGregLong[m]; }
                    break;
                case CAL_JULIAN:
                    JdToJulian(jd, out y, out m, out d);
                    if (m >= 1 && m <= 12) { monShort = MonthGregShort[m]; monLong = MonthGregLong[m]; }
                    break;
                case CAL_JEWISH:
                    JdToJewish(jd, out y, out m, out d);
                    if (y == 0 || m == 0)
                    {
                        hasDow = false;
                    }
                    else if (m >= 1 && m <= 13)
                    {
                        string nm = IsJewishLeapYear(y) ? MonthJewishLeap[m] : MonthJewishNonLeap[m];
                        monShort = nm; monLong = nm;
                    }
                    break;
                case CAL_FRENCH:
                    JdToFrench(jd, out y, out m, out d);
                    if (m >= 1 && m <= 13) { monShort = MonthFrench[m]; monLong = MonthFrench[m]; }
                    break;
            }

            r.Year = y;
            r.Month = m;
            r.Day = d;
            r.DateText = m.ToString(CultureInfo.InvariantCulture) + "/" + d.ToString(CultureInfo.InvariantCulture) + "/" + y.ToString(CultureInfo.InvariantCulture);
            r.AbbrevMonth = monShort;
            r.MonthName = monLong;
            r.HasDow = hasDow;
            if (hasDow)
            {
                long dow = JdDayOfWeekNum(jd);
                r.Dow = dow;
                r.AbbrevDayName = DayNameShort[dow];
                r.DayName = DayNameLong[dow];
            }
            else
            {
                r.AbbrevDayName = "";
                r.DayName = "";
            }
            return r;
        }

        public static long EasterDays(long year, long mode, out int easterMonth, out int easterDay, out string errorMsg)
        {
            easterMonth = 3;
            easterDay = 22;
            errorMsg = null;

            if (year < 1L || year > 7378697629483820644L)
            {
                errorMsg = "easter_days(): Argument #1 ($year) must be between 1 and 7378697629483820644";
                return -1;
            }

            bool useJulian =
                (mode == CAL_EASTER_ALWAYS_JULIAN) ||
                (year <= 1582L && mode != CAL_EASTER_ALWAYS_GREGORIAN) ||
                (year <= 1752L && mode == CAL_EASTER_DEFAULT);

            long golden = (year % 19L) + 1L;
            if (useJulian)
            {
                long a = year % 4L;
                long b = year % 7L;
                long c = year % 19L;
                long d = (19L * c + 15L) % 30L;
                long e = (2L * a + 4L * b - d + 34L) % 7L;
                long sum = d + e + 114L;
                easterMonth = (int)(sum / 31L);
                easterDay = (int)((sum % 31L) + 1L);
                return (easterMonth == 3 ? easterDay : (easterDay + 31)) - 21;
            }
            else
            {
                long cent = (year / 100L) + 1L;
                long corr = (3L * cent) / 4L - 12L;
                long clun = ((8L * cent + 5L) / 25L) - 5L;
                long dom = ((year % 7L) + ((year / 4L) % 7L) - (corr % 7L) - 10L) % 7L;
                if (dom < 0) dom += 7L;
                long epact = (11L * golden + 20L + clun - corr) % 30L;
                if (epact < 0) epact += 30L;
                if ((epact == 25L && golden > 11L) || epact == 24L) epact++;
                long fullMoon = 44L - epact;
                if (fullMoon < 21L) fullMoon += 30L;
                long modDomFm = (dom + fullMoon) % 7L;
                if (modDomFm < 0) modDomFm += 7L;
                long dayRes = fullMoon + 7L - modDomFm;
                if (dayRes > 31L)
                {
                    easterMonth = 4;
                    easterDay = (int)(dayRes - 31L);
                }
                else
                {
                    easterMonth = 3;
                    easterDay = (int)dayRes;
                }
                return dayRes - 21L;
            }
        }

        public static long JdToUnix(long jd, out string errorMsg)
        {
            errorMsg = null;
            if (jd < 2440588L || jd > 106751993607888L)
            {
                errorMsg = "jday must be between 2440588 and 106751993607888";
                return -1;
            }
            return (jd - 2440588L) * 86400L;
        }
    }
}
'@

        if (-not ('AllPhp.CalendarRuntime.PhpCalendarOps' -as [type])) {
            Import-AllPhpCachedTypeBlock 'calendar' $script:ALLPhpCalendarCsCode
        }
