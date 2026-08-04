//
//  Item.swift
//  ScamTriage
//
//  Created by Harrison Wang on 2026-08-04.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
