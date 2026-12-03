package enum ISO8601 {

    public static func format(millisSinceEpoch millis: Int64) -> String {
        let totalSeconds = Int64((Double(millis) / 1000.0).rounded(.down))
        let millisPart = Int(millis - totalSeconds * 1000)

        var secondOfDay = Int(totalSeconds % 86_400)
        var days = totalSeconds / 86_400
        if secondOfDay < 0 {
            secondOfDay += 86_400
            days -= 1
        }

        let (year, month, day) = civil(fromDays: days)
        let hour = secondOfDay / 3600
        let minute = (secondOfDay % 3600) / 60
        let second = secondOfDay % 60

        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
            + "T\(pad(hour, 2)):\(pad(minute, 2)):\(pad(second, 2))"
            + ".\(pad(millisPart, 3))Z"
    }

    private static func civil(fromDays days: Int64) -> (Int, Int, Int) {
        let z = days + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524
                         - dayOfEra / 146_096) / 365
        let year = yearOfEra + era * 400
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let mp = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * mp + 2) / 5 + 1
        let month = mp < 10 ? mp + 3 : mp - 9
        return (Int(month <= 2 ? year + 1 : year), Int(month), Int(day))
    }

    private static func pad(_ value: Int, _ width: Int) -> String {
        var s = String(value)
        while s.count < width { s = "0" + s }
        return s
    }
}
