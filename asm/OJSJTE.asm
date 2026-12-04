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
