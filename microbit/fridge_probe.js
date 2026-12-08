// Cold-Chain Guardian - micro:bit V2 fridge probe (paste into https://makecode.microbit.org, JavaScript tab)
// Sends one line per second over USB serial (115200 baud):  CCG,<temp_c>,<light 0-255>,<seq>
// - temp: on-board sensor (it measures the chip, so it reads a little warm; we calibrate once)
// - light: the LED matrix used as a light sensor; the fridge lamp turns on when the door opens
serial.redirectToUSB()
serial.setBaudRate(BaudRate.BaudRate115200)
let seq = 0
basic.forever(function () {
    let t = input.temperature()
    let l = input.lightLevel()
    serial.writeLine("CCG," + t + "," + l + "," + seq)
    seq += 1
    if (l > 40) { basic.showIcon(IconNames.Square) } else { basic.clearScreen() }   // shows when it "sees" the lamp
    basic.pause(1000)
})
