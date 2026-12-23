package io.github.ccch1mneyyy.dsh_app.phone.background

import io.github.ccch1mneyyy.dsh_app.phone.*
import org.junit.Assert.*
import org.junit.Test

class BackgroundSensitiveParityTest {
    @Test fun backgroundAndMainUseTheSameActionAndHintRules() {
        for (label in listOf("Send", "Delete", "Submit", "Buy now", "发送", "Buyer guide",
            "A guide showing how to buy supplies from local shops")) {
            assertEquals(label, SensitiveWords.confirmHit(label, null) != null, BackgroundTree.isSensitiveLabel(label))
        }
        for (hint in listOf("Verification code", "Passcode", "OTP", "One-time code", "验证码", "hotpot search", "搜索")) {
            assertEquals(hint, SensitiveWords.secretHit(hint, null, null) != null, BackgroundTree.isSecretHint(hint))
        }
    }

    }
