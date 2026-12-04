*********************************************************************
* MODULE   : OJSRES                                                  
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : Resident "trigger" task. Runs as a started task (see    
*            proclib/OJSRES.proc) and WAITs on a common-storage ECB  
*            instead of the batch scheduler's TIME('E') spin-wait or  
*            a fixed-interval re-drive. When OJSJTE (the job/step     
*            termination exit) enqueues a completion and POSTs that   
*            ECB, OJSRES wakes, drains every queued completion (there  
*            may be more than one if several jobs finished close       
*            together), then re-drives OJSCHED.jcl via the internal    
*            reader exactly once for the whole batch.                  
*                                                                     
* SCOPE    : Deliberately narrow. OJSRES does NOT reimplement the      
*            REXX scheduler's decision logic (control-table parsing,  
*            cycle checks, dependency resolution, retries, etc). It    
*            only replaces the "how do we find out something          
*            happened" mechanism - polling STATUS on a timer becomes   
*            an event-driven POST. Once woken, it re-drives the SAME   
*            OJSCHED.jcl job that already runs the real logic. This    
*            keeps the high-confidence REXX/JCL layer as the engine    
*            and limits the Assembler layer to the one thing that      
*            actually needs to be resident and event-driven.           
*                                                                     
* SINGLE-CONSUMER ASSUMPTION IS LOAD-BEARING - see OJSANCH.copy's own   
* header comment. This module advances OJSAHEAD with no CS protection   
* at all, which is only safe because exactly one OJSRES is assumed to   
* ever run against a given anchor. Do not start a second one.           
*                                                                     
* HONEST CONFIDENCE NOTE: the overall shape here (resident WAIT/POST   
* task, common-storage anchor with an eyecatcher, internal-reader job  
* submission, single-consumer circular queue drain) is reasoned          
* through carefully but not run against a real system. Specific areas  
* NOT verified:                                                          
*   1. The exact CVT field names/offsets OJSFANCH (in OJSMAC) uses to  
*      locate CSA - see that macro's header comment.                   
*   2. Internal-reader allocation is shown at the JCL-verified level    
*      only (see OJSASM.jcl): this module opens a DD that JCL/an        
*      operator-issued dynamic allocation must first point at the      
*      internal reader (SYSOUT=(A),SUBSYS=(INTRDR)) - a fully           
*      self-contained SVC 99 call from within this module was          
*      deliberately left out rather than hand-built without being      
*      able to verify the text-unit numbers against this system.       
*   3. CS (Compare and Swap) availability on your Hercules build -      
*      this module doesn't use CS itself (only OJSJTE's producer side   
*      does), but it shares the anchor layout that assumes CS works     
*      correctly there. See OJSJTE's header for the fuller reasoning.   
* Verify all of this against your system's mapping macros/JCL before    
* assembling for anything beyond read-through/study.                    
*********************************************************************
OJSRES   CSECT                                                        
         OJSPROLG R12,OJSRSAVE                                        
*                                                                       
*-- LOCATE OR CREATE THE ANCHOR BLOCK -------------------------------*
         OJSFANCH R2,R3           R2 = ANCHOR ADDR, OR ZERO             
         LTR   R2,R2                                                   
         BNZ   OJSR020            FOUND AN EXISTING ONE - REUSE IT      
         GETMAIN RU,LV=OJSALEN,SP=231,LOC=BELOW  SP=231 = CLASSIC CSA;
*                                  VERIFY THIS SUBPOOL NUMBER AGAINST
*                                  YOUR SYSTEM'S STORAGE ADMIN GUIDE -
*                                  SHOWN HERE FOR PLAIN, BELOW-THE-LINE
*                                  CSA (MVS 3.8J HAS NO ECSA/SP=241;
*                                  THAT IS AN MVS/XA-ERA CONCEPT)
         LR    R2,R1               R2 = NEW ANCHOR ADDRESS               
         USING OJSANCH,R2                                              
         XC    OJSANCH(OJSALEN),OJSANCH   ZEROES OJSAHEAD/OJSATAIL TOO  
         MVC   OJSAEYE,=CL8'OJSANCH2'     BUMPED - SEE OJSANCH.copy     
         B     OJSR030                                                 
OJSR020  DS    0H                                                      
         USING OJSANCH,R2                                              
OJSR030  DS    0H                                                      
         WTO   'OJSRES  - RESIDENT SCHEDULER TRIGGER TASK ACTIVE'      
*                                                                       
*-- MAIN EVENT LOOP --------------------------------------------------*
OJSRLOOP DS    0H                                                      
         WAIT  1,ECB=OJSAECB      BLOCK UNTIL OJSJTE POSTS US           
         XC    OJSAECB,OJSAECB    RE-ARM FOR THE NEXT POST              
*                                                                        
         L     R4,OJSASTOP                                             
         LTR   R4,R4                                                   
         BZ    OJSR040                                                 
         WTO   'OJSRES  - STOP REQUEST RECEIVED, TERMINATING'          
         B     OJSREXIT                                                
*                                                                        
OJSR040  DS    0H                                                      
         L     R4,OJSAHEAD                                             
         C     R4,OJSATAIL                                             
         BE    OJSRLOOP           HEAD=TAIL: QUEUE EMPTY, SPURIOUS      
*                                  WAKE - NOTHING TO DO, WAIT AGAIN      
*                                                                        
*-- DRAIN EVERY QUEUED COMPLETION, THEN RE-DRIVE OJSCHED ONCE FOR THE  --*
*-- WHOLE BATCH. WE DON'T NEED EACH SLOT'S ACTUAL DATA - OJSCHED'S OWN  --*
*-- LOG PICKS UP THE DETAIL; THIS TASK ONLY CARES THAT "ONE OR MORE      --*
*-- THINGS COMPLETED" HAPPENED. ADVANCING OJSAHEAD NEEDS NO CS - ONLY    --*
*-- THIS SINGLE CONSUMER EVER TOUCHES IT (SEE HEADER CAUTION).           --*
OJSRDRN  DS    0H                                                       
         L     R4,OJSAHEAD                                              
         LA    R4,1(R4)                                                 
         C     R4,=A(OJSAQN)                                             
         BL    OJSRDRN2                                                  
         SLR   R4,R4               WRAP TO 0                             
OJSRDRN2 DS    0H                                                        
         ST    R4,OJSAHEAD                                               
         C     R4,OJSATAIL                                               
         BNE   OJSRDRN             MORE STILL QUEUED - KEEP DRAINING     
*                                                                          
         WTO   'OJSRES  - COMPLETIONS RECEIVED, RE-DRIVING OJSCHED'      
         BAL   R9,SUBMITJB        RE-DRIVE THE REXX SCHEDULER PASS       
         B     OJSRLOOP                                                 
*                                                                        
OJSREXIT DS    0H                                                       
         OJSEPILG 0                                                     
*                                                                        
*=====================================================================*
* SUBMITJB - SUBMIT OJSCHED.jcl VIA THE INTERNAL READER.               *
*   Local subroutine, called via BAL R9 / returns via BR R9 (not full  *
*   standard linkage - it only uses R5/R6 as scratch, which OS access  *
*   macros such as OPEN/PUT/CLOSE do not require the caller to have     *
*   preserved, so no save-area juggling is needed for this call).       *
*   Opens the OJSINTR DD (which JCL/dynamic allocation must have        *
*   already pointed at the internal reader - see OJSASM.jcl), PUTs      *
*   the job's 80-byte card images, then CLOSEs - JES2 queues the job    *
*   at CLOSE exactly as it would from TSO SUBMIT or a card reader.      *
*=====================================================================*
SUBMITJB DS    0H                                                      
         OPEN  (OJSINTR,(OUTPUT))                                       
         LA    R5,OJSJCARD                                              
         LA    R6,OJSJCCNT                                              
OJSSJ10  DS    0H                                                       
         LTR   R6,R6                                                    
         BZ    OJSSJ90                                                  
         PUT   OJSINTR,(R5)                                             
         LA    R5,80(R5)                                                
         BCTR  R6,0                                                     
         B     OJSSJ10                                                  
OJSSJ90  DS    0H                                                       
         CLOSE (OJSINTR)                                                
         BR    R9                                                       
*                                                                        
*-- THE JOB THIS TASK SUBMITS: A CARD-IMAGE COPY OF OJSCHED.jcl ------*
*   Each DC below is one 80-byte card image; CL80 pads short lines      *
*   with blanks, so only content length matters, not column position.  *
*   None of these JCL statements need continuation - every one fits    *
*   on a single 80-byte record.                                         *
*----------------------------------------------------------------------*
OJSJCARD DS    0CL80                                                    
         DC    CL80'//OJSCHED  JOB (OJS),''OJS SCHED CYCLE'',CLASS=A,MSGCLASS=A'
         DC    CL80'//RUNEXEC  EXEC PGM=IKJEFT01,DYNAMNBR=25'           
         DC    CL80'//SYSTSPRT DD   SYSOUT=*'                           
         DC    CL80'//SYSTSIN  DD   *'                                  
         DC    CL80'  EX ''OJS.EXEC(OJSCHED)'' ''EXEC'''                
         DC    CL80'/*'                                                
         DC    CL80'//SYSEXEC  DD   DSN=OJS.EXEC,DISP=SHR'              
         DC    CL80'//SYSPROC  DD   DSN=OJS.EXEC,DISP=SHR'              
         DC    CL80'//CTLIN    DD   DSN=OPENJES.CONTROL,DISP=SHR'       
         DC    CL80'//STATEIO  DD   DSN=OPENJES.STATE,DISP=SHR'         
         DC    CL80'//LOGOUT   DD   DSN=OPENJES.LOG,DISP=MOD'           
OJSJCEND EQU   *
OJSJCCNT EQU   (OJSJCEND-OJSJCARD)/80                                   
*                                                                        
OJSINTR  DCB   DDNAME=OJSINTR,DSORG=PS,RECFM=FB,LRECL=80,MACRF=PM       
*                                                                        
*-- LOCAL WORKING STORAGE --------------------------------------------*
OJSRSAVE DS    18F                 THIS MODULE'S OWN SAVE AREA           
*                                                                        
         COPY  OJSANCH                                                  
*                                                                        
*-- REAL SYSTEM CVT DSECT - STANDARD, EXPECTED MACRO CALL, NEEDED BY   *
*-- OJSFANCH FOR CVTPTR/CVTSHRVM (SEE OJSMAC's OWN HEADER COMMENT)      *
         CVT   DSECT=YES,LIST=NO                                        
*                                                                        
         LTORG                                                          
         END   OJSRES                                                   
