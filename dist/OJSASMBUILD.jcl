//OJSASMBD JOB (OJS),'OJS ASM SOURCE LOAD',CLASS=A,MSGCLASS=A,
//             NOTIFY=&SYSUID
//*--------------------------------------------------------------*
//* OPENJES SCHEDULER - MAINFRAME BATCH JOB AUTOMATION            *
//* SUBSYSTEM - V1.1 ASSEMBLER PREVIEW SOURCE LOAD DECK           *
//* LOADS OJSANCH, OJSMAC, OJSRES, OJSJTE, OJSSTOP, AND OJSDIAG   *
//* (READ-ONLY DIAGNOSTIC PROBE - RUN THIS ONE FIRST) INTO        *
//* OJS.ASM FROM INLINE SOURCE - THE SAME SELF-UNLOADING          *
//* PATTERN AS OJSBUILD.jcl, SCOPED TO JUST THESE SIX MEMBERS.    *
//*                                                                *
//* DELIBERATELY SEPARATE FROM OJSBUILD.jcl - READ                *
//* doc/v1-assembler-preview.md BEFORE GOING ANY FURTHER THAN     *
//* THIS. RUN OJSINST.jcl FIRST (IT ALLOCATES OJS.ASM), THEN      *
//* THIS JOB, THEN OJSASM.jcl TO ASSEMBLE AND LINK-EDIT.          *
//*--------------------------------------------------------------*
//STEP1 EXEC PGM=IEBUPDTE,PARM=NEW
//SYSPRINT DD SYSOUT=*
//SYSUT2   DD DSN=OJS.ASM,DISP=SHR
//SYSIN    DD DATA,DLM=@@
./ ADD NAME=OJSANCH,LIST=ALL
*********************************************************************
* MEMBER   : OJSANCH                                                
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : DSECTs for the OJS common-storage anchor block AND for  
*            one slot of its circular completion queue.              
*                                                                     
*            This block lives in CSA (Common Service Area - ordinary  
*            common storage below the 16M line, visible from every   
*            address space) so that OJSJTE (running in a terminating  
*            job's own address space, at job/step termination) can    
*            hand off "a job just ended" to OJSRES (the resident      
*            subsystem task, running in its own address space)        
*            without either one needing cross-memory services. NOTE:  
*            MVS 3.8J is a 24-bit-only system (it predates MVS/XA), so 
*            there is no "extended" (above the line) common storage   
*            to consider here at all - this is plain CSA, not ECSA.   
*                                                                     
*            LAYOUT CHANGE FROM THE ORIGINAL PREVIEW: that release    
*            used a single handoff slot (a busy flag plus one job's    
*            fields) and accepted that a second completion arriving   
*            before OJSRES drained the first would force OJSJTE into   
*            a bounded retry-then-give-up. This release replaces that  
*            with a real multi-slot circular queue: OJSJTE (any number 
*            of concurrent instances, one per terminating job) CS-     
*            protected-claims the next TAIL slot and writes into it;   
*            OJSRES (the single consumer) drains from HEAD forward,    
*            needing no CS since nothing else ever touches HEAD. The   
*            eyecatcher below was bumped from 'OJSANCH1' to 'OJSANCH2' 
*            specifically so an old OJSRES/OJSJTE binary can never      
*            misinterpret a new-layout anchor, or vice versa, if only  
*            some of the reassembled modules get reloaded together.    
*                                                                     
* CAUTION  : Field names/offsets below are this project's OWN         
*            design (not IBM-supplied), so there is no external       
*            mapping macro to cross-check them against - they are     
*            only as correct as this copy book. WHERE this block      
*            lives is discovered via CVTPTR (absolute location 16)    
*            and CVTSHRVM ("beginning of the Common Service Area") -   
*            both real, sourced field names from the actual MVS 3.8J  
*            CVT mapping macro, not guessed placeholders, generated    
*            via a real "CVT DSECT=YES" macro call in each module      
*            that needs them rather than this project's own hand-      
*            copied offsets (see OJSFANCH in OJSMAC.copy for the       
*            full reasoning). Genuinely still open: no single          
*            documented CVT field exists for "CSA length" - the        
*            scan-bound OJSFANCH uses instead is an honestly-labeled    
*            chosen safety limit, not a real CVT field; confirm it's    
*            reasonable for your system's actual CSA suballocation      
*            pattern. SEPARATELY, the CS (Compare and Swap)             
*            instruction the queue's producer side depends on is a       
*            standard S/370 multiprocessing-era instruction that this   
*            project believes Hercules supports, but has not confirmed   
*            against your specific Hercules build/configuration -        
*            see doc/v1-assembler-preview.md for the full risk           
*            framing on the circular queue specifically, which is a      
*            meaningfully higher bar of confidence to clear than          
*            everything else in this preview.                            
*                                                                          
* SINGLE-CONSUMER ASSUMPTION IS LOAD-BEARING: this design is only         
* correct if AT MOST ONE OJSRES instance ever runs against a given        
* anchor at a time. Nothing at the JCL/operational level prevents          
* someone from starting a second OJSRES - if that ever happens, both       
* consumers would race on OJSAHEAD with no CS protecting it, and the        
* "OJSAHEAD needs no CS because there's only one consumer" reasoning         
* this whole design rests on would no longer hold. Treat "run at most        
* one OJSRES" as an operational rule, not something the code enforces.       
*********************************************************************

*=====================================================================*
* OJSASLTD - MAPS ONE QUEUE SLOT. DEFINED BEFORE OJSANCH BELOW SO      
* OJSSLEN (THIS DSECT'S OWN SIZE) IS ALREADY A KNOWN VALUE BY THE TIME  
* OJSANCH'S SLOT ARRAY NEEDS IT - DELIBERATELY AVOIDS A FORWARD          
* REFERENCE IN A DS LENGTH EXPRESSION, WHICH OLDER ASSEMBLERS DON'T      
* ALWAYS RESOLVE RELIABLY. NOT PART OF OJSANCH'S OWN STORAGE LAYOUT -    
* OVERLAY THIS DSECT AT A COMPUTED SLOT ADDRESS (ANCHOR + OJSASLOT +     
* INDEX*OJSSLEN) TO ADDRESS ONE SLOT'S FIELDS SYMBOLICALLY. SEE OJSJTE   
* (PRODUCER) AND OJSRES (CONSUMER) FOR THE ADDRESS ARITHMETIC ITSELF.    
*=====================================================================*
OJSASLTD DSECT                                                        
OJSSJOB  DS    CL8         COMPLETED JOB NAME                         
OJSSJID  DS    CL8         JES JOB ID (E.G. 'JOB12345')                
OJSSRC   DS    CL4         COMPLETION CODE, CHARACTER (E.G. '0000')    
OJSSABND DS    CL1         'Y' IF THIS COMPLETION WAS AN ABEND         
         DS    CL3         PAD TO A ROUND SLOT SIZE                    
OJSSLEN  EQU   *-OJSASLTD                                              

OJSAQN   EQU   20          QUEUE DEPTH (SLOT COUNT) - ONE SLOT'S WORTH  
*                          OF CAPACITY IS DELIBERATELY SACRIFICED (SEE  
*                          THE "FULL" CHECK IN OJSJTE) SO "FULL" AND     
*                          "EMPTY" CAN BE TOLD APART FROM HEAD/TAIL      
*                          ALONE, WITHOUT A SEPARATE COUNTER - THE       
*                          STANDARD CLASSIC CIRCULAR-BUFFER CONVENTION,  
*                          NOT AN OVERSIGHT.                             

OJSANCH  DSECT                                                        
OJSAEYE  DS    CL8         EYECATCHER, 'OJSANCH2'                      
OJSAECB  DS    F           ECB POSTED BY OJSJTE (PRODUCER), WAITED ON   
*                          BY OJSRES (THE SINGLE CONSUMER)               
OJSASTOP DS    F           OPERATOR-REQUESTED STOP FLAG (SEE OJSRES/    
*                          OJSSTOP)                                     
OJSAHEAD DS    F           NEXT SLOT INDEX FOR OJSRES TO CONSUME        
*                          (0-BASED) - NO CS NEEDED, SINGLE CONSUMER     
OJSATAIL DS    F           NEXT SLOT INDEX FOR OJSJTE TO CLAIM AND       
*                          PRODUCE INTO - CS-PROTECTED, SINCE MULTIPLE   
*                          OJSJTE INSTANCES (ONE PER TERMINATING JOB)    
*                          CAN RACE TO CLAIM A SLOT CONCURRENTLY          
OJSASLOT DS    0F          START OF THE SLOT ARRAY (FULLWORD-ALIGNED)   
         DS    (OJSAQN)CL(OJSSLEN)   OJSAQN SLOTS, OJSSLEN BYTES EACH   
OJSALEN  EQU   *-OJSANCH                                               
./ ADD NAME=OJSMAC,LIST=ALL
*********************************************************************
* MEMBER   : OJSMAC                                                  
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : Small reusable macros shared by OJSRES and OJSJTE, so    
*            the standard entry/exit linkage and anchor-lookup code   
*            is written once rather than copy-pasted into both       
*            modules - "keep modules small and independent" applied  
*            to Assembler.                                           
*********************************************************************

*---------------------------------------------------------------------
* OJSPROLG - STANDARD SUBROUTINE PROLOGUE.
*   Saves the caller's registers into the standard 18-word save area
*   pointed to by R13, establishes our own save area chain, and
*   sets up base-register addressability for this CSECT.
*   &BASE  - register to use as this module's base register
*   &SAVE  - address (label) of this module's own 18-word save area
---------------------------------------------------------------------*
         MACRO
         OJSPROLG &BASE,&SAVE
         STM   R14,R12,12(R13)     SAVE CALLER'S REGS IN CALLER'S AREA
         LR    &BASE,R15           ESTABLISH OUR BASE REGISTER
         USING *,&BASE
         LA    R15,&SAVE           POINT TO OUR OWN SAVE AREA
         ST    R13,4(R15)          FORWARD CHAIN: OURS -> CALLER'S
         ST    R15,8(R13)          BACKWARD CHAIN: CALLER'S -> OURS
         LR    R13,R15             R13 NOW ADDRESSES OUR SAVE AREA
         MEND

*---------------------------------------------------------------------
* OJSEPILG - STANDARD SUBROUTINE EPILOGUE.
*   Restores the caller's save-area chain and registers, then returns.
*   &RC - return code to load into R15 before returning (may be a
*         register name or a literal; defaults to leaving R15 alone)
---------------------------------------------------------------------*
         MACRO
         OJSEPILG &RC
         L     R13,4(R13)          RESTORE CALLER'S SAVE AREA ADDRESS
.IFRC    AIF   ('&RC' EQ '').NORC
         LA    R15,&RC
.NORC    ANOP
         L     R14,12(R13)         RESTORE CALLER'S RETURN ADDRESS
         LM    R0,R12,20(R13)      RESTORE CALLER'S REGS 0-12
         BR    R14                 RETURN
         MEND

*---------------------------------------------------------------------
* OJSFANCH - LOCATE THE OJS COMMON-STORAGE ANCHOR BLOCK.
*   Scans forward from the CSA origin (as described by the CVT) for
*   the OJSANCH eyecatcher, bounded by a fixed safety limit so a
*   missing anchor can never scan indefinitely. Leaves the anchor's
*   address in &AREG, or zero if not found (caller MUST check for
*   zero before using it).
*
*   SOURCED, NOT GUESSED: CVTPTR (absolute location 16, the fixed
*   pointer to the CVT) and CVTSHRVM ("lowest address of shared
*   virtual storage area - this address will be the beginning of the
*   Common Service Area (CSA)") are both real, documented fields from
*   the actual MVS 3.8J CVT mapping macro - not illustrative
*   placeholders. This macro assumes the CALLING module has already
*   invoked the real system CVT macro (CVT DSECT=YES,LIST=NO - a
*   completely standard, expected macro call available in any MVS
*   system's macro library) to generate the CVT DSECT, rather than
*   this project maintaining its own hand-copied field offsets - safer
*   and automatically correct for whatever system actually assembles
*   this, rather than a fixed offset this project computed once and
*   might have gotten wrong for your specific system/release.
*
*   STILL GENUINELY OPEN: this project could not find one single,
*   universally-documented CVT field for "CSA length" - unlike CSA's
*   origin, its size is dynamically managed by the Virtual Storage
*   Manager (VSM) rather than exposed as a simple fixed field. Rather
*   than invent a placeholder field name that would look more
*   confirmed than it is, OJSASCAN below is an honestly-labeled fixed
*   scan bound this project chose (not a real CVT field) - generous
*   enough to find a small anchor block GETMAIN'd early in CSA, but
*   bounded so a missing anchor can never cause unbounded scanning.
*   Confirm this bound is reasonable for how CSA is actually
*   suballocated on your system before relying on it.
*   &AREG - register to receive the anchor's address (or zero)
*   &WREG - scratch register, clobbered (holds remaining scan budget)
---------------------------------------------------------------------*
OJSASCAN EQU   65536       CHOSEN SAFETY BOUND, BYTES - NOT A CVT FIELD
         MACRO
         OJSFANCH &AREG,&WREG
         L     &AREG,CVTPTR        CVT ADDRESS - ABSOLUTE LOCATION 16,
*                                  DEFINED BY THE REAL CVT MACRO ITSELF
         USING CVT,&AREG           CALLER MUST HAVE INVOKED THE REAL
*                                  "CVT DSECT=YES,LIST=NO" MACRO ONCE
         L     &AREG,CVTSHRVM      CSA ORIGIN - CONFIRMED FIELD NAME
         DROP  CVT
         LTR   &AREG,&AREG
         BZ    OJSFA90             NO CSA ORIGIN KNOWN - GIVE UP
         LA    &WREG,OJSASCAN      BOUNDED SCAN BUDGET (SEE HEADER)
OJSFA10  DS    0H
         C     &WREG,=F'8'         AT LEAST 8 BYTES LEFT TO CHECK?
         BL    OJSFA90             NO - EXHAUSTED SCAN BOUND, NOT FOUND
         CLC   0(8,&AREG),=CL8'OJSANCH2'
         BE    OJSFA99             FOUND IT - &AREG POINTS TO IT
         LA    &AREG,8(&AREG)      ADVANCE SCAN POINTER
         S     &WREG,=F'8'         DECREMENT REMAINING SCAN BUDGET
         B     OJSFA10
OJSFA90  DS    0H
         SLR   &AREG,&AREG         RETURN ZERO - NOT FOUND
OJSFA99  DS    0H
         MEND
./ ADD NAME=OJSRES,LIST=ALL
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
./ ADD NAME=OJSJTE,LIST=ALL
*********************************************************************
* MODULE   : OJSJTE                                                  
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : Job/Step Termination exit (activated as IEFACTRT via     
*            SMFPRMxx - see OJSASM.jcl and doc/v1-assembler-preview.  
*            md for activation steps). Hands off "this job just       
*            ended" to the resident OJSRES task via the CSA anchor's   
*            circular queue, instead of OJSRES having to poll STATUS   
*            on a timer.                                                
*                                                                     
* *** THIS IS THE HIGHEST-RISK MODULE IN THE ENTIRE PROJECT. ***       
*     It runs INSIDE THE TERMINATING JOB'S OWN ADDRESS SPACE, in       
*     supervisor state, as part of that job's own termination path.   
*     A mistake here - a bad field offset causing an addressing        
*     exception, an infinite spin, anything that doesn't return        
*     control cleanly - affects THAT JOB'S completion, not just this  
*     project. This is fundamentally different from every REXX/JCL/   
*     ISPF file elsewhere in this project, where a mistake fails a     
*     batch job or a screen and nothing more. The circular-queue        
*     enqueue logic below adds a SECOND kind of risk on top of that:    
*     it is lock-free concurrent code (via CS, Compare and Swap),       
*     and multiple instances of THIS SAME MODULE run concurrently,      
*     one per terminating job, all racing to claim queue slots          
*     against each other. Get the CS logic wrong and the failure         
*     mode is queue corruption, not just a missed notification.         
*                                                                       
*     Concretely NOT verified against a real system, and genuinely     
*     dangerous to assume correct without checking:                    
*       1. Whether IEFACTRT is the right/only activation point for     
*          your specific installation's exit conventions.               
*       2. The EXACT parameter-list field offsets used below to        
*          extract job name / job id / completion code / abend flag -  
*          these are placeholder offsets showing INTENT, not           
*          confirmed values. Get the real ones from your system's      
*          SMF exit parameter-list mapping (or IBM's MVS Installation   
*          Exits manual for your release) before this touches a real   
*          job.                                                         
*       3. Register/save-area conventions IEFACTRT actually uses on    
*          entry - shown here as standard OS linkage, which is the     
*          common case, but confirm rather than assume.                 
*       4. That CS (Compare and Swap) is available on your specific     
*          Hercules build/configuration. This project believes it is    
*          - CS is a standard S/370 multiprocessing-era instruction -    
*          but has not confirmed this against a real Hercules run.       
*          See doc/v1-assembler-preview.md for the fuller reasoning      
*          behind why this design should be correct (producer/producer  
*          races resolved by CS itself; producer/consumer races can't    
*          make a "not full" check retroactively wrong, since the        
*          consumer only ever frees capacity, never consumes it) - that  
*          reasoning has NOT been validated by actually running          
*          concurrent terminations against this code.                    
*                                                                         
*     SAFETY DESIGN (this part IS deliberate, not a placeholder):       
*       - If the anchor can't be found, this exit does nothing and     
*         returns immediately - a missing OJSRES task never affects    
*         the job.                                                      
*       - If the queue is full (every slot between here and OJSAHEAD    
*         is still unread), this exit retries a SMALL, BOUNDED number   
*         of times and then simply gives up - it never spins            
*         indefinitely or fails the job over a backed-up notification.  
*         With OJSAQN slots (see OJSANCH) this requires that many        
*         completions to pile up unread, not just one - a large          
*         improvement over the original single-slot preview, but        
*         still not unbounded.                                           
*       - Return code to the SMF exit driver is always 0 ("continue     
*         normal processing") regardless of what happened here.         
*********************************************************************
OJSJTE   CSECT                                                        
         OJSPROLG R12,OJSJSAVE                                        
*                                                                       
         LR    R11,R1              R11 = EXIT PARAMETER LIST (SAVE IT  
*                                  BEFORE R1 GETS REUSED BY ANY MACRO)  
*                                                                        
         OJSFANCH R2,R3            R2 = ANCHOR ADDR, OR ZERO             
         LTR   R2,R2                                                    
         BZ    OJSJEXIT            NOT FOUND - NOTHING TO DO, RETURN     
         USING OJSANCH,R2                                               
*                                                                        
*-- ENQUEUE: CS-PROTECTED CLAIM OF THE NEXT TAIL SLOT ------------------*
*   Bounded attempt count covers both "lost the CS race, try again"     
*   and "queue is full" - either way, give up cleanly after OJSJRETY     
*   attempts rather than spin indefinitely (see header SAFETY DESIGN).   
         LA    R7,OJSJRETY         BOUNDED ATTEMPT COUNT                 
OJSJ010  DS    0H                                                       
         L     R4,OJSATAIL         R4 = OLD TAIL (CS COMPARAND)          
         LA    R5,1(R4)            R5 = CANDIDATE NEW TAIL               
         C     R5,=A(OJSAQN)                                            
         BL    OJSJ015                                                  
         SLR   R5,R5               WRAP TO 0 IF WE REACHED OJSAQN        
OJSJ015  DS    0H                                                       
         C     R5,OJSAHEAD         WOULD THE NEW TAIL COLLIDE WITH        
         BE    OJSJRTRY             HEAD (QUEUE FULL)? IF SO, RETRY/BAIL -*
*                                   HEAD ONLY EVER MOVES TO FREE ROOM,    
*                                   SO A LATER RETRY MAY SUCCEED.         
         CS    R4,R5,OJSATAIL      ATOMIC CLAIM: IF OJSATAIL STILL       
*                                  EQUALS R4(OLD), SET IT TO R5(NEW) AND  
*                                  FALL THROUGH OWNING SLOT R4; ELSE      
*                                  R4 IS REFRESHED WITH THE CURRENT       
*                                  VALUE AND CC IS SET NOT-EQUAL          
         BE    OJSJ020             SUCCESS - SLOT R4 IS OURS              
OJSJRTRY DS    0H                  LOST THE RACE, OR QUEUE WAS FULL -     
         BCTR  R7,0                ONE FEWER ATTEMPT LEFT EITHER WAY      
         LTR   R7,R7                                                     
         BZ    OJSJEXIT            GAVE UP - SEE HEADER SAFETY DESIGN     
         B     OJSJ010              RETRY FROM THE TOP                    
*                                                                          
OJSJ020  DS    0H                                                          
*-- WE NOW OWN SLOT R4 (THE OLD TAIL VALUE) - WRITE INTO IT -------------*
* CAUTION: OJSJOFFn BELOW ARE PLACEHOLDER DISPLACEMENTS INTO THE         
* EXIT PARAMETER LIST (R11) - VERIFY AGAINST YOUR SYSTEM'S ACTUAL        
* IEFACTRT PARAMETER-LIST MAPPING BEFORE TRUSTING THIS EXTRACTION.       
*------------------------------------------------------------------------
         LA    R6,OJSASLOT         R6 = BASE OF THE SLOT ARRAY           
         MH    R4,=AL2(OJSSLEN)    R4 = BYTE OFFSET OF OUR CLAIMED SLOT   
         AR    R6,R4               R6 = ADDRESS OF OUR CLAIMED SLOT       
         USING OJSASLTD,R6                                              
         MVC   OJSSJOB,OJSJOFF1(R11)    PLACEHOLDER: JOB NAME FIELD      
         MVC   OJSSJID,OJSJOFF2(R11)    PLACEHOLDER: JES JOB ID FIELD    
         MVC   OJSSRC,OJSJOFF3(R11)     PLACEHOLDER: COMPLETION CODE     
         MVC   OJSSABND,OJSJOFF4(R11)   PLACEHOLDER: ABEND INDICATOR     
         DROP  OJSASLTD                                                 
         POST  OJSAECB                  WAKE OJSRES (SAFE EVERY TIME -   
*                                        A REDUNDANT POST WHILE ALREADY   
*                                        POSTED IS HARMLESS)              
*                                                                         
OJSJEXIT DS    0H                                                        
         OJSEPILG 0                                                      
*                                                                         
*-- CONSTANTS / LOCAL WORKING STORAGE ----------------------------------*
OJSJRETY EQU   50          BOUNDED ATTEMPT COUNT - TUNE, DO NOT REMOVE    
*                           THE BOUND ITSELF (SEE HEADER SAFETY DESIGN)   
OJSJOFF1 EQU   0           PLACEHOLDER OFFSET - VERIFY (SEE HEADER)       
OJSJOFF2 EQU   8           PLACEHOLDER OFFSET - VERIFY (SEE HEADER)       
OJSJOFF3 EQU   16          PLACEHOLDER OFFSET - VERIFY (SEE HEADER)       
OJSJOFF4 EQU   20          PLACEHOLDER OFFSET - VERIFY (SEE HEADER)       
OJSJSAVE DS    18F         THIS MODULE'S OWN SAVE AREA                    
*                                                                          
         COPY  OJSANCH                                                   
*                                                                          
*-- REAL SYSTEM CVT DSECT - STANDARD, EXPECTED MACRO CALL, NEEDED BY    *
*-- OJSFANCH FOR CVTPTR/CVTSHRVM (SEE OJSMAC's OWN HEADER COMMENT)       *
         CVT   DSECT=YES,LIST=NO                                         
*                                                                          
         LTORG                                                           
         END   OJSJTE                                                    
./ ADD NAME=OJSSTOP,LIST=ALL
*********************************************************************
* MODULE   : OJSSTOP                                                 
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : Companion STOP utility for OJSRES - closes the          
*            "Known operational gap" flagged in the original V1.1    
*            preview (there was no clean way to shut OJSRES down;    
*            cancelling it directly skips its own cleanup path).      
*                                                                     
*            Run as a simple batch utility (see OJSSTOP.jcl). Locates *
*            the CSA anchor, sets OJSASTOP, and POSTs OJSAECB so      
*            OJSRES wakes up, sees the stop request (it already       
*            checks OJSASTOP first thing after every wake - see       
*            OJSRES.asm), and terminates cleanly on its own.          
*                                                                     
*            SAFETY DESIGN, same philosophy as OJSJTE: if the anchor  
*            can't be found - OJSRES was never started, or CSA was    
*            cleared by an IPL since - this utility says so via WTO   
*            and exits normally. It never fails, hangs, or assumes    
*            OJSRES must be running.                                   
*                                                                     
*            This module runs as an ordinary batch job in its own     
*            address space, not inside anyone else's - it does not     
*            carry OJSJTE's "runs inside a terminating job" risk       
*            category. The CVT/CSA-discovery caveat from OJSMAC       
*            still applies equally here, though (see that macro's     
*            header comment).                                          
*********************************************************************
OJSSTOP  CSECT                                                        
         OJSPROLG R12,OJSSSAVE                                        
*                                                                       
         OJSFANCH R2,R3            R2 = ANCHOR ADDR, OR ZERO            
         LTR   R2,R2                                                    
         BNZ   OJSS020                                                  
         WTO   'OJSSTOP - ANCHOR NOT FOUND - OJSRES IS NOT ACTIVE'      
         B     OJSSEXIT                                                 
*                                                                        
OJSS020  DS    0H                                                       
         USING OJSANCH,R2                                               
         MVI   OJSASTOP+3,1        SET STOP FLAG (LOW-ORDER BYTE OF     
*                                  THE FULLWORD FLAG - SEE OJSANCH)      
         POST  OJSAECB             WAKE OJSRES                          
         WTO   'OJSSTOP - STOP REQUEST POSTED TO OJSRES'                
*                                                                         
OJSSEXIT DS    0H                                                        
         OJSEPILG 0                                                      
*                                                                          
OJSSSAVE DS    18F                 THIS MODULE'S OWN SAVE AREA           
*                                                                           
         COPY  OJSANCH                                                   
*                                                                            
*-- REAL SYSTEM CVT DSECT - STANDARD, EXPECTED MACRO CALL, NEEDED BY     *
*-- OJSFANCH FOR CVTPTR/CVTSHRVM (SEE OJSMAC's OWN HEADER COMMENT)        *
         CVT   DSECT=YES,LIST=NO                                          
*                                                                            
         LTORG                                                             
         END   OJSSTOP                                                     
./ ADD NAME=OJSDIAG,LIST=ALL
*********************************************************************
* MODULE   : OJSDIAG                                                 
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : Read-only diagnostic probe. Built directly from real     
*            feedback: someone testing this preview on Hercules-      
*            hosted OS/390 V2R10 hit an S0C1 abend with no way to     
*            tell WHICH mechanism failed. This program isolates the   
*            two candidates - CVT/CSA access (via OJSFANCH, the same   
*            macro OJSRES/OJSJTE/OJSSTOP all use) and the CS           
*            (Compare and Swap) instruction the circular queue          
*            depends on - behind their own WTO messages, so the         
*            LAST message actually printed tells you exactly where       
*            things stopped, even without a dump.                         
*                                                                          
*            NEVER MODIFIES SHARED STORAGE. The CVT/CSA check only        
*            READS. The CS check operates on this program's OWN,          
*            local working storage (OJSDWORD below) - never CSA,          
*            never anything OJSRES/OJSJTE/OJSSTOP would ever touch.       
*                                                                          
*            Run this BEFORE assembling/activating anything else in      
*            this preview - see doc/v1-assembler-preview.md. If this     
*            program itself abends, that tells you precisely which       
*            underlying mechanism your system doesn't support, before    
*            you've risked anything running inside another job's         
*            address space.                                              
*                                                                         
*            Runs as an ordinary batch job in its own address space -    
*            same risk category as OJSSTOP, not OJSJTE's.                
*********************************************************************
OJSDIAG  CSECT
         OJSPROLG R12,OJSDSAVE
*
         WTO   'OJSDIAG - READ-ONLY DIAGNOSTIC, NEVER MODIFIES STORAGE'
         WTO   'OJSDIAG - TESTING CVT/CSA ACCESS VIA OJSFANCH'
*
         OJSFANCH R2,R3            R2 = ANCHOR ADDR, OR ZERO
         LTR   R2,R2
         BNZ   OJSD020
         WTO   'OJSDIAG - ANCHOR NOT FOUND (NORMAL IF OJSRES NEVER RAN)'
         B     OJSD030
OJSD020  DS    0H
         WTO   'OJSDIAG - ANCHOR FOUND - OJSRES MAY ALREADY BE ACTIVE'
OJSD030  DS    0H
         WTO   'OJSDIAG - CVT/CSA ACCESS SUCCEEDED, NO ABEND'
*
         WTO   'OJSDIAG - TESTING CS INSTRUCTION ON LOCAL STORAGE NEXT'
         WTO   'OJSDIAG - IF NO MORE MESSAGES FOLLOW, CS ABENDED HERE'
*
         L     R4,OJSDWORD         EXPECTED VALUE - MATCHES CURRENT
         LA    R5,99               REPLACEMENT VALUE - ARBITRARY,
*                                   NEVER READ BACK OR RELIED ON
         CS    R4,R5,OJSDWORD      LOCAL-STORAGE-ONLY CS - NEVER
*                                  TOUCHES CSA OR ANYTHING SHARED
*
         WTO   'OJSDIAG - CS INSTRUCTION SUCCEEDED - SUPPORTED HERE'
         WTO   'OJSDIAG - ALL CHECKS COMPLETE - NO ABEND'
*
         OJSEPILG 0
*
OJSDWORD DC    F'0'                LOCAL-ONLY CS TARGET - NEVER SHARED
OJSDSAVE DS    18F                 THIS MODULE'S OWN SAVE AREA
*
         COPY  OJSANCH
*
*-- REAL SYSTEM CVT DSECT - STANDARD, EXPECTED MACRO CALL, NEEDED BY *
*-- OJSFANCH FOR CVTPTR/CVTSHRVM (SEE OJSMAC's OWN HEADER COMMENT)   *
         CVT   DSECT=YES,LIST=NO
*
         LTORG
         END   OJSDIAG
./ ENDUP
@@
