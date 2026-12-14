#include <FastLED.h>
#include <LiquidCrystal.h>

#define LED_PIN 6
#define BTN_NEXT 7
#define BTN_START 8
#define BTN_INTERRUPT 2
#define MATRIX_WIDTH 16
#define MATRIX_HEIGHT 8
#define NUM_LEDS (MATRIX_WIDTH * MATRIX_HEIGHT)
#define TASK_COUNT 3
#define TASK_SET_COUNT 6
#define RR_QUANTUM 2

CRGB leds[NUM_LEDS];
LiquidCrystal lcd(12, 11, 5, 4, 3, 9);

struct Task {
  char id;
  int arrival;
  int duration;
  int remaining;
  int deadline;
  int priority;
  CRGB color;
};

const CRGB taskColors[TASK_COUNT] = {
  CRGB(0, 100, 255),
  CRGB(255, 120, 0),
  CRGB(0, 220, 120)
};

Task taskSets[TASK_SET_COUNT][TASK_COUNT] = {
  {{'0',0,8,8,10,3,taskColors[0]},{'1',1,1,1,3,1,taskColors[1]},{'2',2,1,1,4,1,taskColors[2]}},
  {{'0',0,4,4,8,1,taskColors[0]},{'1',0,3,3,10,3,taskColors[1]},{'2',0,2,2,10,3,taskColors[2]}},
  {{'0',0,4,4,5,1,taskColors[0]},{'1',0,4,4,9,1,taskColors[1]},{'2',0,4,4,15,1,taskColors[2]}},
  {{'0',0,6,6,15,1,taskColors[0]},{'1',1,2,2,8,10,taskColors[1]},{'2',2,5,5,13,5,taskColors[2]}},
  {{'0',0,2,2,12,1,taskColors[0]},{'1',0,2,2,12,1,taskColors[1]},{'2',1,6,6,8,2,taskColors[2]}},
  {{'0',0,2,2,3,1,taskColors[0]},{'1',0,2,2,3,2,taskColors[1]},{'2',0,2,2,3,3,taskColors[2]}}
};

enum SystemState {READY, RUNNING, FINISHED, INTERRUPTED};
SystemState currentState = READY;
volatile bool interruptTriggered = false;
int currentTaskSet = 0;
int readyQueue[TASK_COUNT];
int queueFront, queueRear, queueSize;

int XY(int x, int y) {
  if (x < 8) return (y * 8) + x;
  return 64 + (y * 8) + (x - 8);
}

void enqueueTask(int taskIndex) {
  readyQueue[queueRear] = taskIndex;
  queueRear = (queueRear + 1) % TASK_COUNT;
  queueSize++;
}

int dequeueTask() {
  int taskIndex = readyQueue[queueFront];
  queueFront = (queueFront + 1) % TASK_COUNT;
  queueSize--;
  return taskIndex;
}

void onResetInterrupt() {
  if (currentState == FINISHED || currentState == RUNNING)
    interruptTriggered = true;
}

void showReadyScreen() {
  lcd.clear();
  lcd.setCursor(0,0);
  lcd.print("--- SYSTEM READY ---");
  lcd.setCursor(0,1);
  lcd.print("--- Task Set : ");
  lcd.print(currentTaskSet + 1);
  lcd.print(" ---");
  lcd.setCursor(0,3);
  lcd.print("Press Next or Start");
}

void showInterruptAnimation() {
  lcd.clear();
  lcd.setCursor(0,1);
  lcd.print("--SYSTEM RESETTING--");
  lcd.setCursor(0,2);
  lcd.print("--SYSTEM RESETTING--");
  for (int i=0;i<3;i++) {
    fill_solid(leds, NUM_LEDS, CRGB::White);
    FastLED.show();
    delay(100);
    FastLED.clear();
    FastLED.show();
    delay(100);
  }
}

void setup() {
  FastLED.addLeds<WS2812B, LED_PIN, GRB>(leds, NUM_LEDS);
  FastLED.setBrightness(255);
  lcd.begin(20,4);

  pinMode(BTN_NEXT, INPUT_PULLUP);
  pinMode(BTN_START, INPUT_PULLUP);
  pinMode(BTN_INTERRUPT, INPUT_PULLUP);

  attachInterrupt(digitalPinToInterrupt(BTN_INTERRUPT), onResetInterrupt, FALLING);

  showReadyScreen();
}

void loop() {
  if (currentState == READY) {
    if (digitalRead(BTN_START) == LOW) {
      currentState = RUNNING;
      runSimulation(currentTaskSet);
    } else if (digitalRead(BTN_NEXT) == LOW) {
      currentTaskSet = (currentTaskSet + 1) % TASK_SET_COUNT;
      showReadyScreen();
      delay(150);
    }
  }

  if ((currentState == FINISHED || currentState == INTERRUPTED) && interruptTriggered) {
    interruptTriggered = false;
    showInterruptAnimation();
    FastLED.clear();
    FastLED.show();
    currentState = READY;
    showReadyScreen();
  }
}

void runSimulation(int taskSetIndex) {
  const char* algoNames[5] = {"FCFS", "SJF", "Priority", "EDF", "RR"};

  FastLED.clear();
  FastLED.show();

  for (int scheduler=0; scheduler<5; scheduler++) {
    if (interruptTriggered) {
      currentState = INTERRUPTED;
      return;
    }
    
    Task tasks[TASK_COUNT];
    for (int i=0; i<TASK_COUNT; i++) tasks[i] = taskSets[taskSetIndex][i];
    bool missed[TASK_COUNT] = {};
    int currentFCFS = -1, currentSJF = -1, currentRRTask = -1;
    queueFront = queueRear = queueSize = 0;
    bool addedToQueue[TASK_COUNT] = {};
    int prevRRTask = -1;
    int quantumCounter = 0;

    lcd.clear();
    lcd.setCursor(0,0);
    lcd.print("---Running Set: ");
    lcd.print(taskSetIndex + 1);
    lcd.print("---");
    lcd.setCursor(0,1);
    lcd.print("Scheduler: ");
    lcd.print(algoNames[scheduler]);

    for (int t=0; t<MATRIX_WIDTH; t++) {
      if (interruptTriggered) {
        currentState = INTERRUPTED;
        return;
      }

      bool allDone = true;
      for (int i=0; i<TASK_COUNT && allDone; i++)
        if (tasks[i].remaining) allDone = false;
      if (allDone) break;

      int runningTask = -1;

      if (scheduler == 0) {
        if (currentFCFS != -1 && tasks[currentFCFS].remaining)
          runningTask = currentFCFS;
        else {
          int earliest = 100;
          for (int i=0; i<TASK_COUNT; i++) {
            if (tasks[i].remaining && tasks[i].arrival <= t && tasks[i].arrival < earliest) {
              earliest = tasks[i].arrival;
              runningTask = i;
            }
          }
          currentFCFS = runningTask;
        }
      }
      else if (scheduler == 1) {
        if (currentSJF != -1 && tasks[currentSJF].remaining)
          runningTask = currentSJF;
        else {
          int shortest = 100;
          for (int i=0; i<TASK_COUNT; i++) {
            if (tasks[i].remaining && tasks[i].arrival <= t && tasks[i].duration < shortest) {
              shortest = tasks[i].duration;
              runningTask = i;
            }
          }
          currentSJF = runningTask;
        }
      }
      else if (scheduler == 2) {
        int best = 100;
        for (int i=0; i<TASK_COUNT; i++) {
          if (tasks[i].remaining && tasks[i].arrival <= t && tasks[i].priority < best) {
            best = tasks[i].priority;
            runningTask = i;
          }
        }
      }
      else if (scheduler == 3) {
        int best = 100;
        for (int i=0; i<TASK_COUNT; i++) {
          if (tasks[i].remaining && tasks[i].arrival <= t && tasks[i].deadline < best) {
            best = tasks[i].deadline;
            runningTask = i;
          }
        }
      }
      else {
        for (int i=0; i<TASK_COUNT; i++) {
          if (!addedToQueue[i] && tasks[i].arrival == t) {
            enqueueTask(i);
            addedToQueue[i] = true;
          }
        }
        if (prevRRTask != -1) {
          enqueueTask(prevRRTask);
          prevRRTask = -1;
        }
        
        if (currentRRTask == -1 && queueSize > 0) {
          currentRRTask = dequeueTask();
          quantumCounter = 0;
        }
        runningTask = currentRRTask;
      }

      for (int i=0; i<TASK_COUNT; i++) 
        if (tasks[i].remaining && t >= tasks[i].deadline)
          missed[i] = true;

      if (runningTask != -1) {
        leds[XY(t, scheduler)] = tasks[runningTask].color;
        tasks[runningTask].remaining--;
        if (scheduler == 4) {
          quantumCounter++;
          if (tasks[runningTask].remaining == 0) {
            prevRRTask = -1;
            currentRRTask = -1;
            quantumCounter = 0;
          } else if (quantumCounter >= RR_QUANTUM) {
            prevRRTask = runningTask;
            currentRRTask = -1;
            quantumCounter = 0;
          }
        }
      } else 
        leds[XY(t, scheduler)] = CRGB::Black;

      lcd.setCursor(0,2);
      lcd.print("---- Clock:  ");
      if (t < 10) 
        lcd.print("0");
      lcd.print(t);
      lcd.print(" ----");
      lcd.print("        ");
      lcd.setCursor(0,3);
      lcd.print("MissedTask:");
      for (int i=0; i<TASK_COUNT; i++) {
        if (missed[i]) {
          lcd.print(" T");
          lcd.print(tasks[i].id);
        }
      }
      lcd.print("        ");

      if (interruptTriggered) {
        currentState = INTERRUPTED;
        return;
      }
        
      FastLED.show();
      delay(200);
    }

    if (interruptTriggered) {
      currentState = INTERRUPTED;
      return;
    }
      
    delay(400);
  }

  currentState = FINISHED;

  lcd.clear();
  lcd.setCursor(0,0);
  lcd.print("----  COMPLETE  ----");
  lcd.setCursor(0,1);
  lcd.print("  Simulation  Done  ");
  lcd.setCursor(0,2);
  lcd.print("------ Set: ");
  lcd.print(taskSetIndex + 1);
  lcd.print(" ------");
  lcd.setCursor(0,3);
  lcd.print("  Press Reset Btn  ");
}
